#!/usr/bin/env bash
set -euo pipefail

release_repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$release_repo_root"

release_target="${1:-all}"
ads_config_file="lib/config/ads_release.json"
android_properties_file="android/local.properties"
android_signing_file="android/key.properties"
ios_secret_file="ios/Secret.xcconfig"
macos_export_options="macos/ExportOptions.plist"
macos_archive="build/macos/ChessRoom.xcarchive"
macos_export_dir="build/macos/export"
test_admob_publisher="3940256099942544"

fail() {
  echo "Release validation failed: $1" >&2
  exit 1
}

command -v flutter >/dev/null || fail "flutter is not available"
command -v jq >/dev/null || fail "jq is required to validate release configuration"

test -f "$ads_config_file" || fail "$ads_config_file is missing; restore it from the release secrets backup"
jq -e . "$ads_config_file" >/dev/null || fail "$ads_config_file is not valid JSON"

required_ad_keys=(
  BANNER_ID_ANDROID
  OPEN_AD_ID_ANDROID
  REWARD_AD_ID_ANDROID
  REWARD_INTERSTITIAL_AD_ID_ANDROID
  BANNER_ID_IOS
  OPEN_AD_ID_IOS
  REWARD_AD_ID_IOS
  REWARD_INTERSTITIAL_AD_ID_IOS
)

for ad_key in "${required_ad_keys[@]}"; do
  ad_value="$(jq -r --arg key "$ad_key" '.[$key] // empty' "$ads_config_file")"
  test -n "$ad_value" || fail "$ad_key is missing or empty in $ads_config_file"
  [[ "$ad_value" =~ ^ca-app-pub-[0-9]+/[0-9]+$ ]] || fail "$ad_key is not a valid AdMob ad-unit ID"
  [[ "$ad_value" != *"$test_admob_publisher"* ]] || fail "$ad_key is still a Google test ID"
done

validate_android() {
  test -f "$android_properties_file" || fail "$android_properties_file is missing"
  grep -Eq '^AdMobAppId[[:space:]]*=[[:space:]]*ca-app-pub-[0-9]+~[0-9]+[[:space:]]*$' "$android_properties_file" ||
    fail "AdMobAppId is missing or invalid in $android_properties_file"
  grep -Eq "^AdMobAppId[[:space:]]*=[[:space:]]*ca-app-pub-$test_admob_publisher~" "$android_properties_file" &&
    fail "AdMobAppId in $android_properties_file is still a Google test ID"

  test -f "$android_signing_file" || fail "$android_signing_file is missing"
  signing_store_path="$(sed -n 's/^storeFile[[:space:]]*=[[:space:]]*//p' "$android_signing_file" | tail -1)"
  test -n "$signing_store_path" || fail "storeFile is missing from $android_signing_file"
  if ! test -f "android/$signing_store_path" && ! test -f "$signing_store_path"; then
    fail "the production Android keystore referenced by $android_signing_file is missing"
  fi
  return 0
}

validate_ios() {
  command -v python3 >/dev/null || fail "python3 is required for iOS release checks"
  command -v plutil >/dev/null || fail "plutil is required to validate iOS privacy manifests"
  command -v unzip >/dev/null || fail "unzip is required to validate the iOS release IPA"
  plutil -lint ios/ExportOptions.plist >/dev/null || fail "invalid iOS export options"
  python3 tool/validate_ios_release.py --preflight

  test -f "$ios_secret_file" || fail "$ios_secret_file is missing"
  grep -Eq '^GADApplicationIdentifier[[:space:]]*=[[:space:]]*ca-app-pub-[0-9]+~[0-9]+[[:space:]]*$' "$ios_secret_file" ||
    fail "GADApplicationIdentifier is missing or invalid in $ios_secret_file"
  grep -Eq "^GADApplicationIdentifier[[:space:]]*=[[:space:]]*ca-app-pub-$test_admob_publisher~" "$ios_secret_file" &&
    fail "GADApplicationIdentifier in $ios_secret_file is still a Google test ID"

  return 0
}

validate_macos() {
  command -v xcodebuild >/dev/null || fail "xcodebuild is required to build the macOS release"
  test -f "$macos_export_options" || fail "$macos_export_options is missing"

  security find-identity -v -p codesigning |
    grep -q "3rd Party Mac Developer Application" ||
    fail "the Mac App Store application signing identity is missing from the login keychain"
  security find-identity -v |
    grep -q "3rd Party Mac Developer Installer" ||
    fail "the Mac App Store installer signing identity is missing from the login keychain"

  # The export pins both identities by SHA-1, so a rotated certificate has to
  # be written back into the export options rather than silently falling back
  # to whichever distribution identity the keychain offers first.
  while read -r pinned_sha; do
    security find-certificate -c "3rd Party Mac Developer" -a -Z 2>/dev/null |
      grep -q "$pinned_sha" ||
      fail "$macos_export_options pins certificate $pinned_sha, which is not in the login keychain"
  done < <(plutil -extract signingCertificate raw -o - "$macos_export_options";
           plutil -extract installerSigningCertificate raw -o - "$macos_export_options")

  return 0
}

validate_bundled_privacy_manifests() {
  local privacy_audit_dir="$1"

  while IFS= read -r -d '' privacy_manifest; do
    plutil -lint "$privacy_manifest" >/dev/null ||
      fail "$privacy_manifest is not a valid privacy manifest plist"
    privacy_tracking="$(plutil -extract NSPrivacyTracking raw -o - "$privacy_manifest" 2>/dev/null || true)"
    privacy_domains="$(plutil -extract NSPrivacyTrackingDomains json -o - "$privacy_manifest" 2>/dev/null || true)"

    if test "$privacy_tracking" = "true"; then
      test -n "$privacy_domains" ||
        fail "$privacy_manifest enables tracking without declaring tracking domains"
      privacy_domain_count="$(printf '%s' "$privacy_domains" | jq 'length')"
      test "$privacy_domain_count" -gt 0 ||
        fail "$privacy_manifest enables tracking with an empty tracking-domains array"
    elif test -n "$privacy_domains"; then
      privacy_domain_count="$(printf '%s' "$privacy_domains" | jq 'length')"
      if test "$privacy_domain_count" -gt 0; then
        fail "$privacy_manifest declares tracking domains without enabling tracking"
      fi
    fi
  done < <(find "$privacy_audit_dir" -name PrivacyInfo.xcprivacy -print0)

  echo "Validated all privacy manifests embedded in the iOS release IPA."
}

build_android() {
  validate_android
  echo "Building validated Android release bundle..."
  flutter build appbundle --release --dart-define-from-file="$ads_config_file"
}

build_ios() (
  validate_ios
  ios_audit_dir="$(mktemp -d "${TMPDIR:-/tmp}/chess-room-ios.XXXXXX")"
  trap 'rm -rf "$ios_audit_dir"' EXIT
  touch "$ios_audit_dir/build-start"
  echo "Building validated iOS release archive..."
  flutter build ipa --release --dart-define-from-file="$ads_config_file" \
    --export-options-plist=ios/ExportOptions.plist

  # Flutter can report archive success even if the subsequent IPA export failed.
  ios_ipa=""
  for candidate in build/ios/ipa/*.ipa; do
    if [[ -f "$candidate" && "$candidate" -nt "$ios_audit_dir/build-start" ]]; then
      test -z "$ios_ipa" || fail "found multiple newly exported iOS release IPAs"
      ios_ipa="$candidate"
    fi
  done
  test -n "$ios_ipa" || fail "no new IPA was exported; check the Xcode export log"
  unzip -q "$ios_ipa" -d "$ios_audit_dir"
  python3 tool/validate_ios_release.py --payload "$ios_audit_dir/Payload"
  codesign --verify --deep --strict "$ios_audit_dir"/Payload/*.app
  validate_bundled_privacy_manifests "$ios_audit_dir"
)

build_macos() {
  validate_macos
  echo "Building validated macOS release archive..."
  # No AdMob configuration is required: the Google Mobile Ads SDK has no macOS
  # implementation, so the Mac build serves no ads. It shares the iOS bundle
  # identifier, and therefore the same App Store record and the same premium
  # in-app purchase.
  flutter build macos --release
  rm -rf "$macos_archive" "$macos_export_dir"
  xcodebuild -workspace macos/Runner.xcworkspace -scheme Runner \
    -configuration Release -archivePath "$macos_archive" \
    -destination 'generic/platform=macOS' archive
  xcodebuild -exportArchive -archivePath "$macos_archive" \
    -exportPath "$macos_export_dir" -exportOptionsPlist "$macos_export_options"
  echo "Signed Mac App Store package: $macos_export_dir/Chess Room.pkg"
}

case "$release_target" in
  android)
    build_android
    ;;
  ios)
    build_ios
    ;;
  macos)
    build_macos
    ;;
  all)
    build_android
    build_ios
    build_macos
    ;;
  *)
    fail "target must be android, ios, macos, or all"
    ;;
esac

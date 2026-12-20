#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
family="${1:?Usage: capture_store.sh iphone_medium|iphone|iphone_duo|ipad|android DEVICE_ID [inner|outer]}"
device="${2:?Pass a simulator or emulator device ID}"

case "$family" in
  iphone_medium|iphone|iphone_duo|ipad|android) ;;
  *) echo "Unknown capture family: $family" >&2; exit 1 ;;
esac
if (( $# > 2 )) && [[ $# != 3 || "$family" != iphone_duo || ! "$3" =~ ^(inner|outer)$ ]]; then
  echo "Only iphone_duo accepts an optional third argument (inner or outer)." >&2
  exit 1
fi

# Keep flutter drive from uninstalling the app (which would delete its data).
drive=(flutter drive --debug --no-pub --keep-app-running
  --driver=test_driver/release_smoke.dart -d "$device")
if [[ "$family" != android && -n "${CHESS_CAPTURE_APP:-}" ]]; then
  drive+=(--use-application-binary="$CHESS_CAPTURE_APP")
else
  # Release builds omit development plugins from the generated registrant.
  flutter pub get --enforce-lockfile
fi

if [[ "$family" == android ]]; then
  export CHESS_SCREENSHOT_DIR="$PWD/store/screenshots/android"
  for phase in save restore; do
    "${drive[@]}" --target=integration_test/release_smoke_test.dart \
      --dart-define="SMOKE_PHASE=$phase" --dart-define=CAPTURE_STORE=true
    if [[ "$phase" == save ]]; then
      "${ANDROID_HOME:-$HOME/Library/Android/sdk}/platform-tools/adb" \
        -s "$device" shell am force-stop com.appsbay.chess_room
    fi
  done
  exit 0
fi

# Keep the raw QA screens separate from the English product page. Never
# select an earlier run's captures when a simulator or test fails.
mkdir -p build/store-captures
CHESS_SCREENSHOT_DIR=$(mktemp -d "$PWD/build/store-captures/$family.XXXXXX")
export CHESS_SCREENSHOT_DIR
echo "Native captures: $CHESS_SCREENSHOT_DIR"
"${drive[@]}" --target=integration_test/v19_screenshots_test.dart
selection=(python3 -B -m tool.select_store_screenshots "$family" "$CHESS_SCREENSHOT_DIR")
if (( $# == 3 )); then
  selection+=(--display "$3")
fi
"${selection[@]}"

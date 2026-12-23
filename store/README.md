# Chess Room store release assets

The iOS product page uses English captures of Chess Room from the current Flutter interface. The release version comes from `pubspec.yaml`. `asset_manifest.json` records the version and SHA-256 hashes of the local copy and images. The Android set is retained from the earlier listing. Previous validation reports describe their respective releases.

## Metadata

Plain-text fields are under `metadata/<locale>/`. Seven locales have full copy. These are `en-US`, `ar-SA`, `es-ES`, `fr-FR`, `ja`, `zh-Hans`, and `zh-Hant`. Seven more locales have release notes only.

| File | Intended field | Limit |
| --- | --- | ---: |
| `title.txt` | App Store name | 30 |
| `subtitle.txt` | App Store subtitle | 30 |
| `promotional_text.txt` | App Store promotional text | 170 |
| `description.txt` | App description | 4,000 |
| `keywords.txt` | App Store keywords, comma separated | 100 UTF-8 bytes |
| `release_notes.txt` | Version release notes | 4,000 |
| `en-US/google_play_short_description.txt` | Google Play short description | 80 |

The limits for non-keyword fields are in characters. Each comma-separated [keyword](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information/) must contain more than two characters. Count the field content without the final file newline, and preserve Unicode text when uploading. The English title, `Chess Room: Play & Learn Chess`, uses all 30 characters.

The copy describes 71 positions in the daily rotation and 295 exercises in the puzzle library. The library includes daily positions. Do not add the two numbers together. Other supported claims include offline AI games, two players sharing a device, automatic unfinished-game saving, Continue Game, Quick Play, hints, explanations, and combinations including mate in two.

## April 2027 iOS release

Apple's [submission requirements](https://developer.apple.com/app-store/submitting/) specify the iOS 27 SDK or later and a deployment target of iOS 15 or later. Use the [iOS 27.1 SDK or later](https://developer.apple.com/iphone-duo/prepare/) for edge-to-edge support on both Duo displays. Use the local release script for a signed export. It checks the SDK, scene configuration, launch screen, actual IPA version, device families, signature and bundled privacy manifests. Xcode exports locally and keeps the build number from `pubspec.yaml`.

```bash
python3 -B tool/validate_ios_release.py --preflight
./tool/release_build.sh ios
```

In App Store Connect, confirm the version is open and the build number is available before uploading. Check the live App Privacy answers, purchase information, localized copy and screenshots. Complete the Shared Location and Dating and Relationships age-rating declarations with the next update or by January 12, 2027, whichever comes first. See the [App Store Connect release notes](https://developer.apple.com/help/app-store-connect/release-notes/). Local checks cannot verify the account or submit the app.

## Native screenshots

Apple's [screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/) require an iPhone Dynamic Island medium set and a 13-inch iPad set for this universal app. Include the Duo set for April 2027. Apple accepts one to ten opaque images per display group. The inner and outer Duo images share one group. The large iPhone set provides separate artwork for larger screens.

| Folder under `screenshots/` | Target display | Pixels | Selected views |
| --- | --- | --- | --- |
| `iphone_medium/en-US` | iPhone 16 Pro | 1206 × 2622 | Match, puzzle, review, replay, AI |
| `iphone` | iPhone 16 Pro Max | 1320 × 2868 | Match, puzzle, review, replay, AI |
| `iphone_duo` | iPhone Duo, open | 2853 × 2007 | Match, review, replay |
| `iphone_duo` | iPhone Duo, closed | 1398 × 2034 | Puzzle, AI, time control |
| `ipad` | iPad Pro 13-inch (M4) | 2064 × 2752 | Match, puzzle, review, replay, AI |

For 1.9.1, the six Duo images came from the iOS 27.1 simulator. The iPhone 16 Pro and 13-inch iPad images came from iOS 18.5 simulators. The five iPhone 16 Pro Max images came from the Flutter test renderer at 1320 × 2868 with iOS safe-area insets. Verify this group on the target device before submission.

To repeat a native capture, use a booted simulator with the appropriate display. Start with Duo closed. Open it in Device Hub before the inner capture and wait until the window resizes. Keep it open in landscape throughout that run. Run from the repository root.

```bash
./tool/capture_store.sh iphone_medium MEDIUM_ID
./tool/capture_store.sh iphone LARGE_ID
./tool/capture_store.sh ipad IPAD_ID
./tool/capture_store.sh iphone_duo DUO_ID outer
# Unfold in Device Hub.
./tool/capture_store.sh iphone_duo DUO_ID inner
```

For repeated runs, build the simulator test application once and supply `CHESS_CAPTURE_APP` to the capture commands. Rebuild after changing the interface. Unset the variable after capture and run the release script to restore the main entry point before distribution.

```bash
flutter pub get --enforce-lockfile
flutter build ios --debug --simulator --no-pub --target=integration_test/v19_screenshots_test.dart
export CHESS_CAPTURE_APP="$PWD/build/ios/iphonesimulator/Runner.app"
```

The iOS harness uses isolated preferences and disables ad requests. Keep `--keep-app-running` on Flutter driver invocations to preserve installed data. The capture script stages each run separately under `build/store-captures/`. The harness waits for the position board to paint every piece. The script checks the requested display and copies the selected native PNGs without editing or resizing. A Duo run updates only the selected display. Inspect each chosen screen for readability, complete boards and safe areas.

For Android, `./tool/capture_store.sh android EMULATOR_ID` runs the separate save and restore smoke tests. Use a dedicated emulator with a compatible portrait display such as 1080 × 1920. Restore the original display settings afterward.

## Validation

Run the read-only checks before submission. The complete repository check includes Android and the optional large iPhone set. It checks the five local image groups, dimensions, PNG chunk integrity, transparency, duplicates, metadata limits, version and hashes.

```bash
python3 -B -m unittest discover -s tool -p 'test_*.py'
python3 -B tool/validate_store_assets.py --require-screenshots --check-manifest
```

After reviewing intentional copy, image or version changes, run `python3 -B tool/validate_store_assets.py --require-screenshots --write-manifest` and repeat the read-only check.

## Earlier screenshot-order experiment plan for Android

The question is which opening value proposition encourages more visitors to install: a daily learning habit or an immediate game. Use the same five approved captures, captions, locale, dimensions, icon, and listing text in both variants; change only their order.

| Position | Variant A: daily practice first | Variant B: Quick Play first |
| --- | --- | --- |
| 1 | `04-daily-practice.png` | `01-quick-play.png` |
| 2 | `05-learn-from-solutions.png` | `02-play-offline.png` |
| 3 | `03-continue-game.png` | `03-continue-game.png` |
| 4 | `02-play-offline.png` | `04-daily-practice.png` |
| 5 | `01-quick-play.png` | `05-learn-from-solutions.png` |

Variant A tests whether learning and returning daily are the stronger entry point. Variant B tests whether starting an offline match is the stronger entry point. Both are hypotheses.

When console access is available, configure a randomized comparison in one locale and device group with an even allocation where supported. Use store-page conversion to first-time installs as the primary outcome. Define the minimum detectable improvement and stopping rule from the available traffic before starting; follow the console's confidence and sample-size guidance. Avoid changing acquisition campaigns or the app release during the comparison. If in-app attribution supports it, also compare first-session activity completion and Day 1/Day 7 retention; install conversion alone does not establish better retention.

Apple supports testing alternate screenshot presentations with [product page optimization](https://developer.apple.com/app-store/product-page-optimization/). Google Play supports graphics and copy comparisons through [store listing experiments](https://support.google.com/googleplay/android-developer/answer/12053285?hl=en). Check the account's current configuration before setting up either experiment. This plan has not been uploaded or started.

"""Run from the repository root with python3 -m unittest tool.test_validate_ios_release."""

import plistlib
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from tool import validate_ios_release as release


class IOSReleaseTests(unittest.TestCase):
    def setUp(self):
        staging = tempfile.TemporaryDirectory()
        self.addCleanup(staging.cleanup)
        self.payload = Path(staging.name) / "Payload"
        self.app = self.payload / "Chess Room.app"
        self.app.mkdir(parents=True)
        self.info = {
            "DTSDKName": "iphoneos27.0",
            "MinimumOSVersion": "15.0",
            "UIDeviceFamily": [2, 1],
            "CFBundleIdentifier": "com.appsbay.chessRoom1",
            "CFBundleShortVersionString": "2.1.0",
            "CFBundleVersion": "22",
            "UIApplicationSceneManifest": {
                "UIApplicationSupportsMultipleScenes": False,
                "UISceneConfigurations": {
                    "UIWindowSceneSessionRoleApplication": [
                        {"UISceneDelegateClassName": "FlutterSceneDelegate"},
                    ],
                },
            },
            "UILaunchStoryboardName": "LaunchScreen",
        }

    def check_export(self, **changes):
        (self.app / "Info.plist").write_bytes(
            plistlib.dumps({**self.info, **changes}, fmt=plistlib.FMT_BINARY)
        )
        release.check_payload(self.payload, "2.1.0", "22")

    def test_release_version_uses_top_level_pubspec_value(self):
        with patch.object(release, "ROOT", self.payload):
            (self.payload / "pubspec.yaml").write_text(
                "version: '2.1.0+22' # iOS build\ndependencies:\n  version: 1.0.0+1\n"
            )
            self.assertEqual(release.release_version(), ("2.1.0", "22"))

    @patch("tool.validate_ios_release.subprocess.check_output")
    def test_preflight_reads_runner_and_rejects_old_sdk(self, xcrun):
        xcrun.return_value = "27.1\n"
        release.preflight()
        xcrun.return_value = "26.5\n"
        with self.assertRaisesRegex(ValueError, "selected iOS SDK"):
            release.preflight()

    def test_reads_only_the_main_apps_binary_plist(self):
        nested = self.app / "Frameworks" / "App.framework"
        nested.mkdir(parents=True)
        (nested / "Info.plist").write_bytes(plistlib.dumps({}))
        self.check_export()
        self.check_export(DTSDKName="iphoneos28.1", MinimumOSVersion="16.2")

    def test_rejects_incompatible_or_stale_exports(self):
        for key, value in [
            ("DTSDKName", "iphoneos26.5"),
            ("DTSDKName", "iphonesimulator27.1"),
            ("MinimumOSVersion", "14.9"),
            ("UIApplicationSceneManifest", {}),
            ("UIDeviceFamily", [1]),
            ("UIDeviceFamily", [2]),
            ("CFBundleIdentifier", "com.example.test"),
            ("CFBundleShortVersionString", "2.0.0"),
            ("CFBundleVersion", "21"),
        ]:
            with self.subTest(key=key, value=value), self.assertRaisesRegex(ValueError, key):
                self.check_export(**{key: value})

    def test_all_supported_launch_screen_keys(self):
        del self.info["UILaunchStoryboardName"]
        with self.assertRaisesRegex(ValueError, "launch screen"):
            self.check_export()
        for key in ("UILaunchScreen", "UILaunchScreens", "UILaunchStoryboards"):
            with self.subTest(key=key):
                self.check_export(**{key: {}})

    def test_rejects_ambiguous_payload(self):
        (self.payload / "Another.app").mkdir()
        with self.assertRaisesRegex(ValueError, "one main application"):
            self.check_export()

"""Exercise the store validator in a temporary project, without Flutter."""
import contextlib
import functools
import io
import json
from pathlib import Path
import struct
import tempfile
import unittest
from unittest.mock import patch
import zlib

from tool import validate_store_assets as assets


@functools.lru_cache(maxsize=48)
def png(width, height, shade=0, alpha=False, transparent=False):
    def chunk(kind, data):
        crc = zlib.crc32(kind + data)
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", crc)

    header = struct.pack(">IIBBBBB", width, height, 8, 6 if alpha else 2, 0, 0, 0)
    pixel = bytes([shade] * 3) + (b"\xff" if alpha else b"")
    pixels = zlib.compress((b"\0" + pixel * width) * height, level=1)
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header)
            + (chunk(b"tRNS", bytes(6)) if transparent else b"")
            + chunk(b"IDAT", pixels) + chunk(b"IEND", b""))


class StoreAssetTests(unittest.TestCase):
    def setUp(self):
        project = tempfile.TemporaryDirectory()
        self.addCleanup(project.cleanup)
        self.root = Path(project.name)
        self.manifest = self.root / "store/asset_manifest.json"
        self.pubspec = self.root / "pubspec.yaml"
        self.pubspec.write_text("version: '2.0.0-rc.1+19' # fixture\n", encoding="utf-8")
        for name in assets.EXPECTED_METADATA:
            path = self.root / "store/metadata" / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text("Chess\n", encoding="utf-8")

    def capture(self, name, data):
        path = self.root / "store/screenshots" / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)

    def validate(self, *args):
        with patch.object(assets, "ROOT", self.root), contextlib.redirect_stdout(io.StringIO()):
            assets.main(args)

    def test_complete_set_with_localized_filenames_and_one_duo_display(self):
        self.capture("iphone_medium/en-US/chess.png", png(1206, 2622))
        self.capture("iphone/chess.png", png(2736, 1260))
        self.capture("ipad/chess.png", png(2064, 2752))
        self.capture("iphone_duo/chess.png", png(2853, 2007))
        self.capture("android/setup.png", png(1080, 1920))
        self.capture("android/play.png", png(1080, 1920, 1))
        self.validate("--require-screenshots")
        self.assertFalse(self.manifest.exists())
        self.validate("--require-screenshots", "--write-manifest")
        manifest = json.loads(self.manifest.read_text(encoding="utf-8"))
        self.assertEqual(manifest["version"], "2.0.0-rc.1+19")
        self.assertIn("store/metadata/pt-PT/release_notes.txt", manifest["metadata_sha256"])
        self.assertEqual(len(manifest["screenshots"]), 6)
        self.validate("--require-screenshots", "--check-manifest")

    def test_single_staged_group_works_without_store_paths_or_metadata(self):
        capture = self.root / "staging.png"
        capture.write_bytes(png(2034, 1398))
        records = assets.validate_screenshot_group("iphone_duo", [capture])
        self.assertEqual(records[0]["file"], capture.as_posix())
        self.assertEqual(records[0]["width"], 2034)
        with self.assertRaisesRegex(ValueError, "unsupported iphone_medium dimensions"):
            assets.validate_screenshot_group("iphone_medium", [capture])
        with self.assertRaisesRegex(ValueError, "expected 1–10"):
            assets.validate_screenshot_group("iphone_duo", [])

    def test_keywords_are_limited_by_utf8_bytes_excluding_the_final_newline(self):
        keywords = self.root / "store/metadata/ja/keywords.txt"
        keywords.write_text("棋" * 33 + "a\n", encoding="utf-8")
        self.validate()
        keywords.write_text("棋" * 33 + "ab\n", encoding="utf-8")
        with self.assertRaisesRegex(SystemExit, "101 UTF-8 bytes"):
            self.validate()

    def test_keyword_minimum_counts_each_trimmed_term_in_characters(self):
        keywords = self.root / "store/metadata/zh-Hans/keywords.txt"
        for invalid in ("国际象棋, 复盘", "国际象棋,", "AI,training"):
            keywords.write_text(invalid, encoding="utf-8")
            with self.assertRaisesRegex(SystemExit, "each keyword"):
                self.validate()

    def test_manifest_detects_changed_content_and_read_only_checks_never_update_it(self):
        self.capture("iphone_duo/outer.png", png(1398, 2034))
        self.validate("--write-manifest")
        original = self.manifest.read_bytes()
        for path, replacement in [
            (self.pubspec, b"version: 2.0.1+20\n"),
            (self.root / "store/metadata/ja/title.txt", b"New title"),
            (self.root / "store/screenshots/iphone_duo/outer.png", png(1398, 2034, 1)),
        ]:
            with self.subTest(path=path):
                prior = path.read_bytes()
                path.write_bytes(replacement)
                self.validate()
                with self.assertRaisesRegex(SystemExit, "manifest.json is stale"):
                    self.validate("--check-manifest")
                self.assertEqual(original, self.manifest.read_bytes())
                path.write_bytes(prior)

    def test_invalid_files_leave_previous_manifest_untouched(self):
        self.manifest.write_bytes(b"previous")
        self.capture("iphone_duo/bad.png", png(1398, 2034, alpha=True))
        self.capture("iphone_medium/bad.png", png(2556, 1179, transparent=True))
        self.capture("iphone/wrong.png", png(1206, 2622))
        self.capture("ipad/corrupt.png", png(2048, 2732)[:-1] + b"\0")
        with self.assertRaises(SystemExit) as result:
            self.validate("--write-manifest")
        for message in ["iphone_duo/bad.png: screenshots must not contain alpha",
                        "iphone_medium/bad.png: screenshots must not contain alpha",
                        "unsupported iphone dimensions", "CRC"]:
            self.assertIn(message, str(result.exception))
        self.assertEqual(self.manifest.read_bytes(), b"previous")

    def test_duplicate_and_count_checks_are_scoped_to_one_listing(self):
        for index in range(10):
            self.capture(f"iphone_medium/en-US/{index}.png", png(1179, 2556, index))
        self.capture("iphone_medium/ja/0.png", png(1179, 2556))
        self.validate()
        self.capture("iphone_medium/copy.png", png(1179, 2556))
        self.capture("iphone_medium/en-US/extra.png", png(1179, 2556, 10))
        with self.assertRaises(SystemExit) as result:
            self.validate()
        self.assertIn("duplicate of", str(result.exception))
        self.assertIn("iphone_medium/en-US: expected 1–10", str(result.exception))

    def test_required_families_and_android_rules(self):
        self.capture("android/single.png", png(320, 800))
        with self.assertRaises(SystemExit) as result:
            self.validate("--require-screenshots")
        for family in ["iphone_medium", "iphone_duo", "ipad", "iphone"]:
            self.assertIn(f"Missing screenshots for {family}", str(result.exception))
        self.assertIn("android/en-US: expected 2–8", str(result.exception))
        self.assertIn("Google Play requires", str(result.exception))

    def test_malformed_pubspec_does_not_invent_a_version(self):
        self.pubspec.write_text("name: chess\n", encoding="utf-8")
        with self.assertRaisesRegex(SystemExit, "pubspec.yaml"):
            self.validate("--write-manifest")
        self.assertFalse(self.manifest.exists())


if __name__ == "__main__":
    unittest.main()

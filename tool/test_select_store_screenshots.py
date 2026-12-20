"""Regression coverage for the native iOS screenshot selections."""
from pathlib import Path
import tempfile
import unittest

from tool.select_store_screenshots import select
from tool.test_validate_store_assets import png


class ScreenshotSelectionTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.source = self.root / "raw"
        self.source.mkdir()
        self.output = self.root / "store/screenshots"

    def capture(self, width, height):
        for shade, name in enumerate([
            "01-setup-increment-picker", "02-active-match-controls-and-moves",
            "00b-daily-puzzle", "04-game-review-accuracy-san",
            "04b-game-review-san-comparison", "05-game-replay-autoplay-strip",
            "07-one-player-ai-match", "08-arabic-rtl-review",
        ]):
            (self.source / f"{name}.png").write_bytes(png(width, height, shade))

    def test_duo_preserves_the_other_display_and_skips_test_only_images(self):
        self.capture(1398, 2034)
        select("iphone_duo", self.source, self.root, display="outer")
        dest = self.output / "iphone_duo"
        outer = {file: file.read_bytes() for file in dest.glob("*.png")}
        self.assertEqual(len(outer), 3)
        self.capture(2853, 2007)
        select("iphone_duo", self.source, self.root, display="inner")
        self.assertEqual(len(list(dest.glob("*.png"))), 6)
        for file, expected in outer.items():
            self.assertEqual(file.read_bytes(), expected)
        self.assertEqual((dest / "03-inner-review.png").read_bytes(),
                         (self.source / "04-game-review-accuracy-san.png").read_bytes())
        self.assertFalse(list(dest.glob("*arabic*")))

    def test_duo_wrong_fold_state_rejected_before_copy(self):
        self.capture(1398, 2034)
        with self.assertRaisesRegex(ValueError, "Expected Duo inner, captured outer"):
            select("iphone_duo", self.source, self.root, display="inner")
        self.assertFalse(self.output.exists())

    def test_mixed_size_or_wrong_family_leaves_previous_set_intact(self):
        self.capture(1206, 2622)
        select("iphone_medium", self.source, self.root)
        dest = self.output / "iphone_medium/en-US"
        self.assertEqual(len(list(dest.glob("*.png"))), 5)
        previous = {file: file.read_bytes() for file in dest.glob("*.png")}
        with self.assertRaisesRegex(ValueError, "unsupported ipad"):
            select("ipad", self.source, self.root)
        (self.source / "02-active-match-controls-and-moves.png").write_bytes(png(2622, 1206))
        with self.assertRaisesRegex(ValueError, "size changed"):
            select("iphone_medium", self.source, self.root)
        for file, expected in previous.items():
            self.assertEqual(file.read_bytes(), expected)

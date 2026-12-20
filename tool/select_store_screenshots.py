"""Select native English iOS screenshots without resampling or editing them."""
import argparse
from pathlib import Path
import shutil

from tool.validate_store_assets import APPLE_SIZES, ROOT, validate_screenshot_group


def select(family, source, root=ROOT, display=None):
    # The QA suite also captures partial scroll states, Settings and an RTL
    # check. Publish only the views selected for the English product page.
    match = source / "02-active-match-controls-and-moves.png"
    first = validate_screenshot_group(family, [match])[0]
    size = (first["width"], first["height"])
    duo = family == "iphone_duo"
    inner = duo and min(size) == 2007
    if display is not None:
        if not duo:
            raise ValueError("Only iphone_duo accepts a display selection")
        actual = "inner" if inner else "outer"
        if actual != display:
            raise ValueError(f"Expected Duo {display}, captured {actual} ({size[0]} x {size[1]}). "
                             "Check the fold state in Device Hub and repeat.")
    # The top of the review shows the full accuracy card and the board.
    review = "04-game-review-accuracy-san.png"
    if inner:
        names = {
            "01-inner-match.png": match.name,
            "03-inner-review.png": review,
            "05-inner-replay.png": "05-game-replay-autoplay-strip.png",
        }
    elif duo:
        names = {
            "02-outer-puzzle.png": "00b-daily-puzzle.png",
            "04-outer-ai.png": "07-one-player-ai-match.png",
            "06-outer-time-control.png": "01-setup-increment-picker.png",
        }
    else:
        names = {
            "01-play-chess.png": match.name,
            "02-daily-puzzle.png": "00b-daily-puzzle.png",
            "03-review.png": review,
            "04-replay.png": "05-game-replay-autoplay-strip.png",
            "05-play-ai.png": "07-one-player-ai-match.png",
        }

    destination = root / "store/screenshots" / family
    if family == "iphone_medium":
        destination /= "en-US"
    selected = [source / name for name in names.values()]
    records = validate_screenshot_group(family, selected)
    if any((s["width"], s["height"]) != size for s in records):
        raise ValueError("Device size changed during capture. Repeat in one orientation.")
    # A second Duo run updates just its own display. Validate the combined
    # files before replacing anything, including existing manual additions.
    retained = [p for p in destination.glob("*.png") if p.name not in names]
    validate_screenshot_group(family, retained + selected)
    destination.mkdir(parents=True, exist_ok=True)
    for target, capture in names.items():
        shutil.copyfile(source / capture, destination / target)
    print(f"Selected {len(names)} captures at {size[0]} x {size[1]} for {destination}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("family", choices=sorted(APPLE_SIZES))
    parser.add_argument("source", type=Path)
    parser.add_argument("--display", choices=("inner", "outer"))
    args = parser.parse_args()
    try:
        select(args.family, args.source, display=args.display)
    except (ValueError, OSError) as error:
        parser.exit(1, f"Screenshot selection failed: {error}\n")

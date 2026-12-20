#!/usr/bin/env python3
"""Validate local store copy and native PNG captures. Read-only by default."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import struct
import zlib

ROOT = Path(__file__).resolve().parents[1]
LIMITS = {"title": 30, "subtitle": 30, "promotional_text": 170,
          "keywords": 100, "description": 4000, "release_notes": 4000,
          "google_play_short_description": 80}
LOCALES = {"en-US", "ar-SA", "es-ES", "fr-FR", "ja", "zh-Hans", "zh-Hant"}
NOTES_LOCALES = {"en-AU", "en-CA", "en-GB", "es-MX", "fr-CA", "pt-BR", "pt-PT"}
COMMON_FIELDS = set(LIMITS) - {"google_play_short_description"}
EXPECTED_METADATA = {f"{locale}/{field}.txt"
                     for locale in LOCALES for field in COMMON_FIELDS}
EXPECTED_METADATA.update(f"{locale}/release_notes.txt" for locale in NOTES_LOCALES)
EXPECTED_METADATA.add("en-US/google_play_short_description.txt")
# https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/
# Compare shortest side first. Both Duo displays belong to one screenshot set.
APPLE_SIZES = {
    "iphone_medium": {(1179, 2556), (1206, 2622)},
    "iphone": {(1260, 2736), (1290, 2796), (1320, 2868), (1284, 2778), (1242, 2688)},
    "ipad": {(2064, 2752), (2048, 2732)},
    "iphone_duo": {(1398, 2034), (2007, 2853)},
}
# The complete local release package covers all five families.
FAMILIES = set(APPLE_SIZES) | {"android"}


def inspect_png(data):
    """Check the PNG chunk stream and CRCs, without changing the native image."""
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError("invalid PNG signature")
    offset = 8
    header = None
    saw_idat = False
    saw_palette = False
    has_transparency_chunk = False
    while offset < len(data):
        if len(data) - offset < 12:
            raise ValueError("truncated PNG chunk")
        length, kind = struct.unpack(">I4s", data[offset:offset + 8])
        end = offset + 12 + length
        if end > len(data):
            raise ValueError("truncated PNG chunk payload")
        payload = data[offset + 8:offset + 8 + length]
        expected_crc = struct.unpack(">I", data[end - 4:end])[0]
        if zlib.crc32(kind + payload) & 0xffffffff != expected_crc:
            raise ValueError(f"invalid {kind!r} PNG chunk CRC")
        if header is None and kind != b"IHDR":
            raise ValueError("IHDR must be the first PNG chunk")
        if kind == b"IHDR":
            if header is not None or length != 13:
                raise ValueError("invalid or duplicate IHDR")
            header = struct.unpack(">IIBBBBB", payload)
            width, height, depth, color, compression, filtering, interlace = header
            depths = {0: {1, 2, 4, 8, 16}, 2: {8, 16}, 3: {1, 2, 4, 8},
                      4: {8, 16}, 6: {8, 16}}
            if (width == 0 or height == 0 or depth not in depths.get(color, set())
                    or compression != 0 or filtering != 0 or interlace not in (0, 1)):
                raise ValueError("invalid PNG image header")
        elif kind == b"PLTE":
            if not payload or length % 3 or length > 768 or saw_idat:
                raise ValueError("invalid PNG palette")
            saw_palette = True
        elif kind == b"tRNS":
            has_transparency_chunk = True
        elif kind == b"IDAT":
            saw_idat = True
        elif kind == b"IEND":
            if length != 0 or not saw_idat or end != len(data):
                raise ValueError("invalid PNG ending or missing image data")
            if header[3] == 3 and not saw_palette:
                raise ValueError("indexed PNG is missing its palette")
            return {"width": header[0], "height": header[1],
                    "bit_depth": header[2], "color_type": header[3],
                    "has_transparency_chunk": has_transparency_chunk}
        offset = end
    raise ValueError("PNG is missing IEND")


def app_version(root):
    pubspec = (root / "pubspec.yaml").read_text(encoding="utf-8")
    versions = re.findall(
        r"""^version:[ \t]*(['"]?)(\d+\.\d+\.\d+(?:-[\w.-]+)?(?:\+[\w.-]+)?)\1[ \t]*(?:#.*)?$""",
        pubspec, re.MULTILINE,
    )
    if len(versions) != 1:
        raise ValueError("Expected a single top-level version in pubspec.yaml")
    return versions[0][1]


def validate_metadata(root, failures):
    metadata_root = root / "store/metadata"
    metadata = sorted(metadata_root.glob("*/*.txt"))
    actual_metadata = {path.relative_to(metadata_root).as_posix() for path in metadata}
    for missing in sorted(EXPECTED_METADATA - actual_metadata):
        failures.append(f"Missing metadata/{missing}")
    for unexpected in sorted(actual_metadata - EXPECTED_METADATA):
        failures.append(f"Unexpected metadata/{unexpected}")
    hashes = {}
    for path in metadata:
        relative = path.relative_to(root).as_posix()
        data = path.read_bytes()
        hashes[relative] = hashlib.sha256(data).hexdigest()
        raw = data.decode("utf-8").replace("\r\n", "\n")
        value = raw[:-1] if raw.endswith("\n") else raw
        limit = LIMITS.get(path.stem)
        # https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information/
        if path.stem == "keywords":
            length, unit = len(value.encode("utf-8")), "UTF-8 bytes"
            if any(len(term.strip()) <= 2 for term in value.split(",")):
                failures.append(f"{relative}: each keyword must exceed two characters")
        else:
            length, unit = len(value), "characters"
        if limit is not None and (not value.strip() or length > limit):
            failures.append(f"{relative}: {length} {unit} (limit {limit})")
    return hashes


def validate_screenshot_group(family, paths):
    """Read one device/locale's native captures. Return records or raise ValueError."""
    if family not in FAMILIES:
        raise ValueError(f"Unknown screenshot family: {family}")
    screenshots = []
    failures = []
    seen = {}
    for entry in paths:
        path = Path(entry)
        if path.suffix.lower() != ".png":
            failures.append(f"{path}: expected a native PNG capture")
            continue
        try:
            data = path.read_bytes()
            details = inspect_png(data)
        except (OSError, ValueError) as error:
            failures.append(f"{path}: {error}")
            continue
        short, long = sorted((details["width"], details["height"]))
        if family in APPLE_SIZES and (short, long) not in APPLE_SIZES[family]:
            failures.append(f"{path}: unsupported {family} dimensions {short}x{long}")
        if family == "android":
            # https://support.google.com/googleplay/android-developer/answer/9866151
            if short < 320 or long > 3840 or 10 * long > 23 * short:
                failures.append(f"{path}: Google Play requires 320–3840px and at most 2.3:1")
            if details["color_type"] != 2 or details["bit_depth"] != 8:
                failures.append(f"{path}: Google Play PNG screenshots must use 24-bit RGB encoding")
        if details["color_type"] in (4, 6) or details["has_transparency_chunk"]:
            failures.append(f"{path}: screenshots must not contain alpha or tRNS transparency")
        digest = hashlib.sha256(data).hexdigest()
        if digest in seen:
            failures.append(f"{path}: duplicate of {seen[digest]}")
        else:
            seen[digest] = path
        screenshots.append({"file": path.as_posix(), **details, "sha256": digest})
    minimum, maximum = (2, 8) if family == "android" else (1, 10)
    if not minimum <= len(seen) <= maximum:
        failures.append(f"expected {minimum}–{maximum} distinct screenshots, found {len(seen)}")
    if failures:
        raise ValueError("\n".join(failures))
    return screenshots


def validate_screenshots(root, require_screenshots, failures):
    screenshots = []
    screenshot_root = root / "store/screenshots"
    groups = {}
    for path in sorted(screenshot_root.rglob("*")):
        if not path.is_file() or path.name.startswith("."):
            continue
        relative = path.relative_to(screenshot_root)
        family = relative.parts[0]
        if family not in FAMILIES or len(relative.parts) not in (2, 3):
            failures.append(f"{relative}: expected a screenshot under FAMILY/[LOCALE/]")
            continue
        # Unlocalized directories hold the default English listing.
        locale = relative.parts[1] if len(relative.parts) == 3 else "en-US"
        groups.setdefault((family, locale), []).append(path)
    if require_screenshots:
        for family in sorted(FAMILIES - {family for family, _ in groups}):
            failures.append(f"Missing screenshots for {family}")
    for (family, locale), paths in groups.items():
        try:
            records = validate_screenshot_group(family, paths)
        except ValueError as error:
            failures.extend(f"{family}/{locale}: {message}" for message in str(error).splitlines())
            continue
        for record in records:
            record["file"] = Path(record["file"]).relative_to(root).as_posix()
            screenshots.append(record)
    return screenshots


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--require-screenshots", action="store_true",
                        help="Require every local release screenshot family")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--check-manifest", action="store_true",
                      help="Compare validated files and version with store/asset_manifest.json")
    mode.add_argument("--write-manifest", action="store_true",
                      help="Replace store/asset_manifest.json after successful validation")
    args = parser.parse_args(argv)
    failures = []
    try:
        version = app_version(ROOT)
        metadata = validate_metadata(ROOT, failures)
        screenshots = validate_screenshots(ROOT, args.require_screenshots, failures)
    except (OSError, ValueError) as error:
        raise SystemExit(str(error)) from error
    if failures:
        raise SystemExit("\n".join(failures))
    manifest = {"version": version, "metadata_files": len(metadata),
                "metadata_sha256": metadata, "screenshots": screenshots}
    path = ROOT / "store/asset_manifest.json"
    if args.check_manifest:
        try:
            stored = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, ValueError) as error:
            raise SystemExit(f"Cannot read {path}: {error}") from error
        if stored != manifest:
            raise SystemExit("store/asset_manifest.json is stale. Review changes before --write-manifest.")
    if args.write_manifest:
        path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print(f"Validated {version}: {len(metadata)} metadata files and {len(screenshots)} screenshots.")


if __name__ == "__main__":
    main()

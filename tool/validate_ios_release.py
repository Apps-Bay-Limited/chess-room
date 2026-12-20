#!/usr/bin/env python3
"""Check the selected iOS SDK and the main application in an exported IPA."""

import argparse
import plistlib
import re
import subprocess
from pathlib import Path
from xml.parsers.expat import ExpatError

ROOT = Path(__file__).resolve().parents[1]
# https://developer.apple.com/app-store/submitting/ (April 2027)
MIN_SDK = 27
MIN_TARGET = 15


def require_version(key, value, minimum, prefix=""):
    match = re.fullmatch(re.escape(prefix) + r"([0-9]+)(?:\.[0-9]+)*", str(value))
    if not match or int(match[1]) < minimum:
        raise ValueError(f"{key} must be {prefix}{minimum}.0 or newer, found {value!r}")


def release_version():
    source = (ROOT / "pubspec.yaml").read_text(encoding="utf-8")
    matches = re.findall(
        r"""^version:[ \t]*(['"]?)(\d+\.\d+\.\d+)\+(\d+(?:\.\d+)*)\1[ \t]*(?:#.*)?$""",
        source, re.MULTILINE,
    )
    if len(matches) != 1:
        raise ValueError("expected version: <release>+<build> in pubspec.yaml")
    return matches[0][1:]


def check_startup(info):
    # Runner uses a static Flutter scene, with no custom scene factory.
    manifest = info.get("UIApplicationSceneManifest")
    configs = manifest.get("UISceneConfigurations") if isinstance(manifest, dict) else None
    scenes = configs.get("UIWindowSceneSessionRoleApplication") if isinstance(configs, dict) else None
    if not isinstance(scenes, list) or not any(
        isinstance(scene, dict)
        and isinstance(scene.get("UISceneDelegateClassName"), str)
        and scene["UISceneDelegateClassName"].strip()
        for scene in scenes
    ):
        raise ValueError("UIApplicationSceneManifest needs Runner's application scene delegate")
    # Xcode can generate an empty UILaunchScreen dictionary.
    name = info.get("UILaunchStoryboardName")
    if isinstance(name, str) and name.strip():
        return
    for key in ("UILaunchScreen", "UILaunchScreens", "UILaunchStoryboards"):
        if isinstance(info.get(key), dict):
            return
    raise ValueError("missing iOS launch screen configuration in Info.plist")


def preflight():
    sdk = subprocess.check_output(
        ["xcrun", "--sdk", "iphoneos", "--show-sdk-version"], text=True
    ).strip()
    require_version("selected iOS SDK", sdk, MIN_SDK)
    check_startup(plistlib.loads((ROOT / "ios/Runner/Info.plist").read_bytes()))
    print(f"Checked iOS SDK {sdk} and Runner launch configuration.")


def check_payload(payload, version, build):
    apps = list(payload.glob("*.app"))
    if len(apps) != 1:
        raise ValueError(f"expected one main application in Payload, found {len(apps)}")
    app = apps[0]
    info = plistlib.loads((app / "Info.plist").read_bytes())
    if not isinstance(info, dict):
        raise ValueError("Info.plist must contain a dictionary")
    require_version("DTSDKName", info.get("DTSDKName"), MIN_SDK, "iphoneos")
    require_version("MinimumOSVersion", info.get("MinimumOSVersion"), MIN_TARGET)
    check_startup(info)

    # These are Chess Room release invariants, independent of SDK policy.
    families = info.get("UIDeviceFamily")
    if not isinstance(families, list) or 1 not in families or 2 not in families:
        raise ValueError("UIDeviceFamily must retain iPhone and iPad support")
    for key, expected in (
        ("CFBundleIdentifier", "com.appsbay.chessRoom1"),
        ("CFBundleShortVersionString", version),
        ("CFBundleVersion", build),
    ):
        if info.get(key) != expected:
            raise ValueError(f"expected {key} {expected!r}, found {info.get(key)!r}")
    print(f"Verified Chess Room {version}+{build}, {info['DTSDKName']}, "
          f"iOS {info['MinimumOSVersion']}+, iPhone and iPad.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--preflight", action="store_true")
    mode.add_argument("--payload", type=Path, help="extracted IPA Payload directory")
    args = parser.parse_args()
    try:
        version, build = release_version()
        if args.preflight:
            preflight()
        else:
            check_payload(args.payload, version, build)
    except (OSError, ValueError, ExpatError, plistlib.InvalidFileException,
            subprocess.CalledProcessError) as error:
        parser.exit(1, f"iOS release validation failed: {error}\n")


if __name__ == "__main__":
    main()

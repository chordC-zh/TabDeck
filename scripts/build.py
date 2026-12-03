#!/usr/bin/env python3
"""Build and package the Apple silicon release using Apple's Command Line Tools."""
from pathlib import Path
import hashlib
import plistlib
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / ".build"
VERSION = "1.0.10"
BUILD = "11"


def main():
    OUTPUT.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=OUTPUT) as staging:
        app = Path(staging) / "TabDeck.app"
        contents = app / "Contents"
        executable = contents / "MacOS" / "TabDeck"
        executable.parent.mkdir(parents=True)
        resources = contents / "Resources"
        resources.mkdir()
        info = plistlib.loads((ROOT / "Resources/Info.plist").read_bytes())
        info.update(CFBundleIdentifier="local.chord.TabbedGroups", CFBundleExecutable="TabDeck",
                    CFBundleShortVersionString=VERSION, CFBundleVersion=BUILD,
                    CFBundleDevelopmentRegion="zh_CN", LSMinimumSystemVersion="14.0")
        (contents / "Info.plist").write_bytes(plistlib.dumps(info))
        shutil.copyfile(ROOT / "LICENSE", resources / "LICENSE")
        shutil.copyfile(ROOT / "Resources/TabDeck.icns", resources / "TabDeck.icns")
        sources = sorted((ROOT / "Sources").rglob("*.swift"))
        subprocess.run(["xcrun", "swiftc", "-O", "-swift-version", "5", "-target",
                        "arm64-apple-macos14.0", "-module-cache-path", OUTPUT / "module-cache",
                        "-import-objc-header", ROOT / "Sources/Accessibility/Tabbed-Bridging-Header.h",
                        *sources, "-o", executable], check=True)
        subprocess.run(["codesign", "--force", "--sign", "-", "--options", "runtime", app], check=True)
        subprocess.run(["codesign", "--verify", "--deep", "--strict", app], check=True)
        archive = Path(staging) / "TabDeck-Mac.zip"
        subprocess.run(["ditto", "-c", "-k", "--norsrc", "--keepParent", app, archive], check=True)
        subprocess.run(["unzip", "-tq", archive], check=True)
        archive.replace(OUTPUT / archive.name)
    archive = OUTPUT / "TabDeck-Mac.zip"
    digest = hashlib.sha256(archive.read_bytes()).hexdigest()
    (OUTPUT / "SHA256SUMS.txt").write_text(f"{digest}  {archive.name}\n")
    print(archive)


if __name__ == "__main__":
    main()

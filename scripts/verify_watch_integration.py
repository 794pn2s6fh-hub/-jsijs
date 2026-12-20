#!/usr/bin/env python3
from pathlib import Path
import plistlib
import re
import sys

root = Path(__file__).resolve().parents[1]
ios_pbx = (root / "Facet.xcodeproj/project.pbxproj").read_text()
watch_pbx = (root / "FacetWatch/FacetWatch.xcodeproj/project.pbxproj").read_text()
info_path = root / "FacetWatch/WatchInfo.plist"
info = plistlib.loads(info_path.read_bytes())

checks = {
    "watch bundle identifier": info.get("CFBundleIdentifier") == "$(PRODUCT_BUNDLE_IDENTIFIER)",
    "companion points to iOS host": info.get("WKCompanionAppBundleIdentifier") == "com.huami.facet",
    "WatchKit app marker": info.get("WKWatchKitApp") is True,
    "independent watch execution": info.get("WKRunsIndependentlyOfCompanionApp") is True,
    "watch target bundle ID": "com.huami.facet.watchkitapp" in watch_pbx,
    "watch product embedded in PlugIns": "Embed Watch Companion" in ios_pbx and "dstSubfolderSpec = 13;" in ios_pbx,
    "Watch app embed enables CodeSignOnCopy": bool(re.search(
        r"(?s)[A-F0-9]{24} /\* Facet Watch App\.app in Embed Watch Companion \*/ = \{[^}]*CodeSignOnCopy",
        ios_pbx,
    )),
    "cross-project target reference": "FacetWatch/FacetWatch.xcodeproj" in ios_pbx,
    "no obsolete watch-only bundle ID": "com.huami.facet.watchonly" not in watch_pbx,
    "Watch AppIcon uses watchOS platform": False,
}

# Validate the watchOS asset catalog entry. An iOS-platform AppIcon in a watchOS
# target causes actool to fail with: "AppIcon did not have any applicable content".
icon_path = root / "FacetWatch/Sources/Assets.xcassets/AppIcon.appiconset/Contents.json"
try:
    icon_catalog = __import__("json").loads(icon_path.read_text())
    checks["Watch AppIcon uses watchOS platform"] = any(
        image.get("platform") == "watchos"
        and image.get("idiom") == "universal"
        and image.get("filename") == "AppIcon.png"
        for image in icon_catalog.get("images", [])
    )
except Exception:
    checks["Watch AppIcon uses watchOS platform"] = False

# Confirm the embed phase uses the Watch product reference and Xcode's app-extension folder.
phase = re.search(r'(?s)/\* Embed Watch Companion \*/\s*=\s*\{(.*?)\n\s*\};', ios_pbx)
checks["PlugIns copy phase has a product"] = bool(phase and "Facet Watch App.app" in ios_pbx and "dstPath = \"\";" in phase.group(1))

packager = (root / "scripts/package_combined_ipa.sh").read_text()
checks["IPA archive keeps Payload root"] = (
    "--keepParent Payload" in packager
    and "Payload/Facet.app/Info.plist" in packager
)

for name, passed in checks.items():
    print(f"{'PASS' if passed else 'FAIL'}: {name}")
if not all(checks.values()):
    sys.exit(1)

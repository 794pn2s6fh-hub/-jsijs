# Watch companion packaging / installation notes

The Apple Watch app must be embedded inside the iPhone host IPA and linked to its companion bundle identifier. For this project:

- iPhone host: `com.huami.facet`
- Watch app: `com.huami.facet.watchkitapp`
- Companion key in Watch `Info.plist`: `WKCompanionAppBundleIdentifier = com.huami.facet`
- Watch app supports independent launch: `WKRunsIndependentlyOfCompanionApp = true`

## Xcode 26+ bundle path

The combined bundle is:

```text
Payload/
└── Facet.app/
    ├── Info.plist                         # com.huami.facet
    └── PlugIns/
        ├── FacetWidgets.appex             # existing iOS widget extension
        └── Facet Watch App.app/            # com.huami.facet.watchkitapp
            ├── Info.plist
            └── Facet Watch App
```

Do not manually place the Watch `.app` in `Facet.app/Watch/`. In Xcode 26, that older destination fails with the message that the watchOS app is a Foundation extension and must be embedded in the parent app's `PlugIns` directory. The integration script creates a real cross-project target dependency and a PlugIns copy phase.

## Build on Mac

```sh
brew install xcodegen
python3 FacetWatch/generate_pbxproj.py
xcodegen generate --spec project.yml
python3 scripts/integrate_watch_project.py
python3 scripts/verify_watch_integration.py
xcodebuild -project Facet.xcodeproj -scheme Facet \
  -configuration Release -sdk iphoneos ARCHS=arm64 \
  CODE_SIGNING_ALLOWED=NO build
```

To make the IPA from the resulting `Facet.app`:

```sh
bash scripts/package_combined_ipa.sh \
  "path/to/Facet.app" \
  "Facet_iOS-watchOS.ipa"
```

The script fails rather than creating an IPA if it cannot find the Watch app in `PlugIns`, the Watch bundle ID is wrong, or its companion ID does not point to the iOS host.

## Sideloading checklist

1. Use the **combined `.ipa`**, not the iOS-only `.tipa`.
2. After re-signing, inspect the IPA again. It must still contain `Payload/Facet.app/PlugIns/Facet Watch App.app/Info.plist`.
3. The nested Watch app must retain bundle ID `com.huami.facet.watchkitapp` and companion ID `com.huami.facet`.
4. If the installer says “This IPA has no embedded Watch app,” it has received an IPA without that nested bundle or it stripped the Watch app while re-signing. Return to the original combined IPA and use a tool that preserves and signs the nested Watch app.
5. A correctly structured IPA is necessary but not sufficient: watchOS still validates the Watch app's code signature, provisioning profile, entitlements, and paired-device installation state.

The CI artifact is currently unsigned to preserve the original project workflow. This is a packaging artifact for a sideloader to sign; it is not a pre-signed Ad Hoc IPA. A fully signed distribution build needs matching Apple development/distribution signing material and provisioning profiles for both bundle IDs.

### watchOS file-picker limitation (build compatibility)

SwiftUI `fileImporter`, `fileExporter`, and `FileDocument` are unavailable on watchOS. The watch target therefore uses a small `facetFileImporter` compatibility modifier to keep the original import processing code type-checkable, while file-selection buttons are disabled and explain the platform limitation. Settings JSON export writes `Facet-settings.json` into the watch app's Documents directory. This does not alter the iOS app's file import/export behavior.

## Build fixes for Series 7 / watchOS 26.5

The Watch compile step explicitly targets `arm64_32`, the architecture used by Apple Watch Series 7. `BinaryPlist.swift` uses `UInt64` for fixed-width byte emission and the 2^32 threshold so it does not rely on a 64-bit native `Int`. CI also runs a binary-plist round-trip regression test. The IPA packager uses `ditto --keepParent` to retain the top-level `Payload/` directory.

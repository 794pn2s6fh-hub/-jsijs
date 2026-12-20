# Facet Watch — experimental watchOS companion

This is the native watchOS companion target embedded in the iOS Facet host app. It targets Apple Watch Series 7 on watchOS 26.5, with a minimum deployment target of watchOS 26.0. The companion does not use WatchConnectivity or forward operations to the iPhone; it runs its experimental ported mechanisms from the watchOS process itself.

## Porting approach

The watch UI is rebuilt in SwiftUI for the small display, while the operation layer reuses Facet's existing models, file paths, preference domains, database queries, backup formats, validation, and write/restore routines wherever possible. The purpose is to test those original mechanisms from a process running on watchOS, even when the paths, daemons, entitlements, or private APIs turn out not to exist there.

The current watch target includes:

- AirDrop preference and timeout model.
- NanoRegistry / Watch Pairing preference model.
- Liquid Glass preference catalog and writes.
- CarPlay wallpaper cache discovery, CPBitmap template decoding/rendering, backup, replacement, and restore. The original UIImage-based private CPBitmap helper is replaced by a watch-only stub that deliberately selects the existing template-renderer fallback.
- Passcode artwork cache scan, validation, transactional replacement, and restore.
- Custom app icon import, WebClip / IconState operations, and restore.
- Home Screen layout scan, AI organization requests, preview/apply, snapshots, and restore.
- SpringBoard and Camera preference switches.
- Status Bar override encoding, storage, presets, diagnostics, and restore.
- Call-recording tone replacement, silence assets, immutable-file handling, and restore.
- FrontBoard SQLite badge read/write and backup operations.
- Wallet card artwork discovery, image conversion, replacement, backup, and restore.
- Portable Facet settings export/import and session diagnostics.

The original iOS source tree is preserved in `OriginalFacetSources/` for reference and for mechanisms/UI that are not linked into this watch target. In particular, the original `NeoSpringView` refresh/respring host is not included in the watch target because it is an iOS UIKit/WebKit host rather than a standalone file-operation model. No substitute respring behavior was invented.

## Build and embedding

Open `../FacetCombined.xcworkspace` and build the `Facet` scheme. The iOS host project has a cross-project dependency on `FacetWatch`, and its `Embed Watch Companion` phase copies `Facet Watch App.app` into `Facet.app/PlugIns/` (the required Xcode 26+ destination). Do not package the watch app manually into `Watch/`.

The checked-in project can be regenerated with:

```sh
python3 generate_pbxproj.py
cd ..
xcodegen generate --spec project.yml
python3 scripts/integrate_watch_project.py
python3 scripts/verify_watch_integration.py
```

`build.sh` builds the watch target by itself for diagnostics; it does not create the combined IPA. Use the root `.github/workflows/build.yml` for the combined IPA build.

## Important experimental detail

The original mechanism source retains iOS-specific absolute `/private/var/mobile/...` paths, private XPC service names, FrontBoard database assumptions, TelephonyUI and NanoRegistry locations, and iOS preference-domain names. They have intentionally not been redirected to an iPhone or replaced with simulated success. A successful build would only show that the app bundle can be built for watchOS; it would not prove that watchOS contains those resources or grants access to them.

This project is an experiment, not a claim that watchOS 26.5 is jailbroken or that these iOS mechanisms will work on Apple Watch. Some operations may fail at compile time against a particular SDK or at runtime due to missing platform APIs, services, paths, or entitlements. The diagnostics and session log are there to record those results.

## Source and license

Facet is distributed under GPL-3.0. See `OriginalFacetSources/LICENSE` and `OriginalFacetSources/THIRD_PARTY_NOTICES.md`.

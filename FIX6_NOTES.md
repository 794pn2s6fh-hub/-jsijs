# Facet FIX 6 — isolate Xcode products by platform

## Error found in the supplied Xcode 27.1 CI log

The iOS target failed while importing `ZIPFoundation`:

```text
Module file '.../build/ZIPFoundation.swiftmodule/arm64-apple-watchos.swiftmodule'
is incompatible with this Swift compiler: built for incompatible target
Unable to resolve module dependency: 'ZIPFoundation'
```

The combined iOS + watchOS `xcodebuild` invocation explicitly passed one global
`CONFIGURATION_BUILD_DIR=$RUNNER_TEMP/build`. That setting overrides Xcode's
per-platform product layout, so the Watch build could place the Watch-flavoured
ZIPFoundation Swift module in the same products directory used by the iOS
compiler. The iOS target then attempted to load a watchOS module.

## Changes

- Removed the global `CONFIGURATION_BUILD_DIR` override from the combined workspace build.
- The combined build now uses `-derivedDataPath $RUNNER_TEMP/CombinedDerivedData`.
- The iOS app is retrieved from Xcode's platform-specific
  `Build/Products/Release-iphoneos/Facet.app` directory.
- The independent Watch validation build uses its own
  `$RUNNER_TEMP/WatchDerivedData` directory.
- Added `scripts/verify_build_layout.py` and run it in GitHub Actions. It fails
  early if a shared `CONFIGURATION_BUILD_DIR` override is reintroduced.

Apple documents `CONFIGURATION_BUILD_DIR` as the base path used for the target's
configuration products and notes that Watch apps are separate targets. Keeping
Xcode's default derived product paths preserves platform segregation.

## Validation in this environment

- Workflow static checks passed.
- Build-layout regression guard passed.
- Shell script syntax checks passed.
- ZIP structure and contents validated.

The actual Xcode 27.1 iOS + watchOS build still needs to run in GitHub Actions;
this environment does not contain Xcode or the iOS/watchOS SDKs.

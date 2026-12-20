# Facet — one iOS app with an embedded watchOS companion

This repository builds **one iOS IPA containing both the iPhone host and its Apple Watch companion**. It is not a watch-only IPA and does not package two unrelated apps side by side.

## Correct bundle relationship

- iOS host: `com.huami.facet`
- watchOS app: `com.huami.facet.watchkitapp`
- `WKCompanionAppBundleIdentifier`: `com.huami.facet`
- watchOS deployment target: watchOS 26.0 (target device: Apple Watch Series 7 on watchOS 26.5)
- Xcode 26+ embed location: `Facet.app/PlugIns/Facet Watch App.app`

The main `Facet.xcodeproj` contains the iOS host and references the watch target project at `FacetWatch/FacetWatch.xcodeproj`. The iOS `Facet` target has a real cross-project target dependency on `FacetWatch` and an `Embed Watch Companion` copy phase with `dstSubfolderSpec = 13` (`PlugIns`). The build therefore compiles the watch target as part of the host app build. The packaging script only packages and validates that output; it does not fabricate a Watch folder or patch bundle IDs after the fact.

Open `FacetCombined.xcworkspace` in Xcode. Build the `Facet` scheme to build the host and embedded Watch companion together. The `FacetWatch` scheme can also be used to build the watch app target separately for testing.

## GitHub Actions

The workflow is at `.github/workflows/build.yml`. On push to `main`, pull requests, tags (`v*`), or manual dispatch it:

1. Generates the watch project and XcodeGen iOS project.
2. Integrates the Watch project as an embedded companion target.
3. Verifies the Bundle IDs, companion plist key, and PlugIns embed phase.
4. Runs the existing isolated regression checks.
5. Builds the iOS host with its watchOS dependency.
6. Creates `Facet_<version>_iOS-watchOS.ipa` and checks the actual ZIP contents for `Payload/Facet.app/PlugIns/Facet Watch App.app/Info.plist`.
7. Also creates an explicitly iPhone-only TrollStore `.tipa` artifact; it intentionally excludes the Watch bundle.

The GitHub runner must be a macOS runner with Xcode 27 and the iOS/watchOS SDKs, and must provide the repository's existing `xcode-27` runner label. The workflow installs XcodeGen and `ldid` with Homebrew.

## Signing and sideloading

The workflow currently creates an **unsigned combined IPA**, matching the repository's existing signing-disabled CI flow. Use a sideloading tool that signs and preserves nested Watch bundles. After any re-signing, inspect the resulting IPA and confirm `Payload/Facet.app/PlugIns/Facet Watch App.app/Info.plist` is still present. If the sideloader removes or fails to sign the nested Watch app, the iPhone app can install while the Watch companion remains unavailable; this is a signing/installer limitation, not a missing build target.

For direct Xcode installation, select the `Facet` scheme and a paired iPhone destination. Assign a development team and enable automatic signing for both projects; the Apple Watch must be paired and available to Xcode. A proper signed distribution also requires matching provisioning profiles for the iOS host and watchOS bundle.

## Important distinction

- `Facet_..._iOS-watchOS.ipa` — combined host + Watch companion.
- `Facet_..._iOS-only.tipa` — iPhone-only TrollStore package, not a Watch install package.

The structure check is automated. A successful static packaging check does not replace a real Xcode build, signing, installation, and on-device test; this environment cannot run Xcode.

## WatchOS compile-fix notes

The Watch target avoids SwiftUI modifiers unavailable on watchOS (`textSelection`, `keyboardType`, `fileImporter`, and `fileExporter`). Numeric badge edits are validated in the Binding instead of relying on an iOS-only keyboard modifier. Watch file-picker call sites use an explicitly inert compatibility modifier because the standard document picker APIs are not available on watchOS; corresponding picker controls remain disabled rather than pretending to work.

Mechanism logging now hops explicitly to `MainActor` through `logFacet(_:)`, and immutable preference-key constants used by detached work are declared `nonisolated`. This removes the Swift 6 actor-isolation warnings found in the previous CI log. The workflow runs a Watch-source preflight and Swift parser pass before invoking Xcode.

The binary-plist encoder now uses fixed-width `UInt64` for byte emission and the 2^32 boundary, avoiding the `Int` overflow that broke the `arm64_32` architecture used by Apple Watch Series 7. The CI preflight includes a binary-plist round-trip test and explicitly builds the Watch app for `arm64_32`. The combined IPA packager also uses `ditto --keepParent` so the archive retains the required top-level `Payload/` directory checked by its own validation step.

The Watch copy of `Hotd0gShim.m` now imports `TargetConditionals.h` and excludes the iOS-only `fsgetpath` syscall branch when `TARGET_OS_WATCH` is set. The iOS host copy remains unchanged. On watchOS, the inode enumeration optimization returns no path and the existing provider-walk/error handling remains in place; this is a compile-compatibility guard, not a claim that the iOS-private XPC or sandbox-grant mechanism is available on Apple Watch.

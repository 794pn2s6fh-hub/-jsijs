# Facet FIX 5 — watchOS compile guard

## Error fixed from the supplied Xcode 27.1 log

`FacetWatch/Sources/Access/Hotd0gShim.m:793` called `syscall(SYS_fsgetpath, ...)`. The watchOS SDK marks `syscall(2)` unavailable, so Clang stopped the `arm64_32` Watch build.

The Watch target now imports `TargetConditionals.h` and compiles an explicit `TARGET_OS_WATCH` branch in `PathForInode(...)` that returns `nil` without calling the unavailable system call. The original `fsgetpath` path lookup remains in the non-Watch branch, and the original iOS host source file is unchanged.

This is a compile-time compatibility guard for the Watch target. It does not make the iOS-private VoiceShortcuts XPC / sandbox-extension mechanism available on watchOS; runtime support must be tested independently on the device.

## Checks run in this environment

- 32 Watch Swift source files parsed successfully with `swiftc -frontend -parse`.
- Watch-source preflight passed, including the new `TARGET_OS_WATCH` guard check.
- Binary plist round-trip / `arm64_32` fixed-width checks passed.
- Watch integration and PlugIns embedding structure checks passed.
- Info.plist and asset catalog JSON validation passed.
- GitHub Actions YAML syntax validation passed.
- ZIP archive integrity checked after packaging.

The full Xcode build was not run in this environment. The next verification is the existing GitHub Actions `arm64_32` Watch build on the Xcode 27 runner.

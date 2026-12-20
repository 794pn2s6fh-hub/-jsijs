#!/usr/bin/env python3
"""Preflight checks for watchOS source compatibility and Swift syntax."""
from __future__ import annotations
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCES = ROOT / "FacetWatch" / "Sources"
BANNED = {
    r"\.textSelection\s*\(": "SwiftUI textSelection is unavailable on watchOS",
    r"\.keyboardType\s*\(": "SwiftUI keyboardType is unavailable on watchOS",
    r"\.fileImporter\s*\(": "SwiftUI fileImporter is unavailable on watchOS",
    r"\.fileExporter\s*\(": "SwiftUI fileExporter is unavailable on watchOS",
}

def main() -> int:
    swift_files = sorted(SOURCES.rglob("*.swift"))
    if not swift_files:
        print("ERROR: no Watch Swift sources found", file=sys.stderr)
        return 1

    failures: list[str] = []
    for path in swift_files:
        content = path.read_text(encoding="utf-8")
        for pattern, message in BANNED.items():
            if re.search(pattern, content):
                failures.append(f"{path.relative_to(ROOT)}: {message}")

    for required in ("pickerPresented", "importerPresented", "showImporter"):
        if not any(re.search(rf"@State\s+private\s+var\s+{required}\b", p.read_text(encoding="utf-8")) for p in swift_files):
            failures.append(f"Missing @State declaration used by watch file-import compatibility: {required}")

    binary_plist = SOURCES / "Mechanisms" / "BinaryPlist.swift"
    binary_source = binary_plist.read_text(encoding="utf-8") if binary_plist.exists() else ""
    if "func beBytes(_ value: UInt64, _ count: Int)" not in binary_source:
        failures.append("BinaryPlist.swift must use fixed-width UInt64 for byte serialization (arm64_32 safety)")
    if "UInt64(1) << 32" not in binary_source:
        failures.append("BinaryPlist.swift must use a typed UInt64 2^32 boundary")
    if re.search(r"(?:<|<=)\s*0x1_0000_0000", binary_source):
        failures.append("BinaryPlist.swift contains an untyped 2^32 comparison that can overflow on arm64_32")

    # The Watch target shares a source-level copy of the original Hotd0g shim.
    # syscall(SYS_fsgetpath, ...) is unavailable in the watchOS SDK, so the
    # inode-scan optimization must be compiled out under TARGET_OS_WATCH while
    # remaining intact for iOS builds.
    shim = ROOT / "FacetWatch" / "Sources" / "Access" / "Hotd0gShim.m"
    shim_source = shim.read_text(encoding="utf-8") if shim.exists() else ""
    if "#import <TargetConditionals.h>" not in shim_source:
        failures.append("Hotd0gShim.m must import TargetConditionals.h")
    watch_guard = re.search(
        r"#if\s+TARGET_OS_WATCH(?P<body>.*?)#else(?P<ios>.*?)#endif",
        shim_source,
        flags=re.S,
    )
    if not watch_guard:
        failures.append("Hotd0gShim.m PathForInode must guard syscall with TARGET_OS_WATCH")
    else:
        if "syscall(" in watch_guard.group("body"):
            failures.append("Hotd0gShim.m still calls syscall in the TARGET_OS_WATCH branch")
        if "syscall(SYS_fsgetpath" not in watch_guard.group("ios"):
            failures.append("Hotd0gShim.m must preserve iOS fsgetpath behavior in the non-Watch branch")

    if failures:
        for item in failures:
            print(f"ERROR: {item}", file=sys.stderr)
        return 1

    swiftc = "swiftc"
    for path in swift_files:
        result = subprocess.run([swiftc, "-frontend", "-parse", str(path)], text=True, capture_output=True)
        if result.returncode:
            failures.append(f"{path.relative_to(ROOT)}: Swift parser failed\n{result.stderr.strip()}")
    if failures:
        for item in failures:
            print(f"ERROR: {item}", file=sys.stderr)
        return 1

    print(f"PASS: {len(swift_files)} Watch Swift files parsed")
    print("PASS: no known iOS-only SwiftUI modifiers remain in the Watch target")
    print("PASS: file-import compatibility state bindings are declared")
    print("PASS: iOS-only fsgetpath syscall is excluded from watchOS builds")
    return 0

if __name__ == "__main__":
    raise SystemExit(main())

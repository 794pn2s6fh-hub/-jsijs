#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WATCH_SOURCE="$ROOT/FacetWatch/Sources/Mechanisms/BinaryPlist.swift"
IOS_SOURCE="$ROOT/Sources/Core/BinaryPlist.swift"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# The shared serializer must not regress to native-width Int byte emission.
grep -Fq 'func beBytes(_ value: UInt64, _ count: Int)' "$WATCH_SOURCE"
grep -Fq 'UInt64(1) << 32' "$WATCH_SOURCE"
if grep -Eq '(<|<=)[[:space:]]*0x1_0000_0000' "$WATCH_SOURCE"; then
  echo 'ERROR: untyped 2^32 threshold can overflow Int on arm64_32' >&2
  exit 1
fi

# Keep the iOS and watchOS versions in sync so the same archive code is tested.
cmp -s "$WATCH_SOURCE" "$IOS_SOURCE" || {
  echo 'ERROR: iOS and watchOS BinaryPlist.swift implementations differ' >&2
  exit 1
}

cat > "$TMP/main.swift" <<'SWIFT'
import Foundation

let value = BPValue.dict([
    ("name", .string("Facet Watch")),
    ("version", .int(100_000)),
    ("enabled", .bool(true)),
    ("nested", .array([.int(1), .int(255), .int(256), .int(65_536), .string("Київ")]))
])
let data = BinaryPlist.encode(value)
guard data.starts(with: Data("bplist00".utf8)) else {
    fatalError("Binary plist header is missing")
}
let decoded = try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
guard let dict = decoded as? [String: Any],
      dict["name"] as? String == "Facet Watch",
      dict["version"] as? Int == 100_000,
      dict["enabled"] as? Bool == true,
      let nested = dict["nested"] as? [Any],
      nested.count == 5,
      nested[0] as? Int == 1,
      nested[1] as? Int == 255,
      nested[2] as? Int == 256,
      nested[3] as? Int == 65_536,
      nested[4] as? String == "Київ" else {
    fatalError("Binary plist round-trip failed: \(decoded)")
}
print("PASS: binary plist round-trip (\(data.count) bytes)")
SWIFT

swiftc "$WATCH_SOURCE" "$TMP/main.swift" -o "$TMP/binary-plist-test"
"$TMP/binary-plist-test"
echo 'PASS: fixed-width UInt64 serialization guards arm64_32 builds'
echo 'PASS: iOS and watchOS serializer copies are identical'

#!/bin/bash
set -euo pipefail

# Package an already-built iOS host app that has its watchOS companion embedded
# by the Xcode target dependency. We never synthesize the Watch folder here.
if [[ $# -lt 2 ]]; then
  echo "Usage: $0 <Facet.app> <output.ipa>" >&2
  exit 2
fi

IOS_APP="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
OUT="$2"
mkdir -p "$(dirname "$OUT")"
OUT="$(cd "$(dirname "$OUT")" && pwd)/$(basename "$OUT")"

[[ -d "$IOS_APP" ]] || { echo "iOS app not found: $IOS_APP" >&2; exit 1; }
[[ -f "$IOS_APP/Info.plist" ]] || { echo "Missing iOS Info.plist" >&2; exit 1; }

plist() { /usr/libexec/PlistBuddy -c "Print :$2" "$1" 2>/dev/null; }
HOST_ID="$(plist "$IOS_APP/Info.plist" CFBundleIdentifier)"
[[ "$HOST_ID" == "com.huami.facet" ]] || {
  echo "Unexpected iOS host bundle ID: $HOST_ID" >&2
  exit 1
}

# Xcode 26+ places the embedded watchOS application in PlugIns, not Watch/.
WATCH_APP=""
while IFS= read -r candidate; do
  [[ -d "$candidate" ]] || continue
  candidate_id="$(plist "$candidate/Info.plist" CFBundleIdentifier || true)"
  if [[ "$candidate_id" == "com.huami.facet.watchkitapp" ]]; then
    WATCH_APP="$candidate"
    break
  fi
done < <(find "$IOS_APP/PlugIns" -maxdepth 1 -type d -name '*.app' -print 2>/dev/null | sort)

[[ -n "$WATCH_APP" ]] || {
  echo "ERROR: embedded Watch companion not found under $IOS_APP/PlugIns" >&2
  echo "The IPA would trigger: 'This IPA has no embedded Watch app.'" >&2
  echo "Expected bundle ID: com.huami.facet.watchkitapp" >&2
  exit 1
}

WATCH_INFO="$WATCH_APP/Info.plist"
COMPANION_ID="$(plist "$WATCH_INFO" WKCompanionAppBundleIdentifier)"
[[ "$COMPANION_ID" == "$HOST_ID" ]] || {
  echo "Watch companion points to '$COMPANION_ID', expected '$HOST_ID'." >&2
  exit 1
}
WATCH_FLAG="$(plist "$WATCH_INFO" WKWatchKitApp)"
[[ "$WATCH_FLAG" == "true" ]] || {
  echo "Watch bundle is missing WKWatchKitApp=true." >&2
  exit 1
}
WATCH_EXEC="$(plist "$WATCH_INFO" CFBundleExecutable)"
[[ -f "$WATCH_APP/$WATCH_EXEC" ]] || {
  echo "Watch executable is missing: $WATCH_APP/$WATCH_EXEC" >&2
  exit 1
}

# Guard against the obsolete/manual layout that caused the previous error.
if [[ -e "$IOS_APP/Watch/FacetWatch.app" || -e "$IOS_APP/Watch/Facet Watch App.app" ]]; then
  echo "Obsolete Watch/ embedding detected. The companion must be in PlugIns/." >&2
  exit 1
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/Payload"
ditto "$IOS_APP" "$TMP/Payload/Facet.app"
rm -f "$OUT"
(
  cd "$TMP"
  ditto -c -k --sequesterRsrc --keepParent Payload "$OUT"
)

# Verify the archive itself, not just the source app bundle.
/usr/bin/unzip -Z1 "$OUT" | grep -Fxq 'Payload/Facet.app/Info.plist'
/usr/bin/unzip -Z1 "$OUT" | grep -Fxq "Payload/Facet.app/PlugIns/$(basename "$WATCH_APP")/Info.plist"
printf 'Created combined IPA: %s\n' "$OUT"
printf '  Host: %s\n' "$HOST_ID"
printf '  Watch: %s (%s)\n' "$(basename "$WATCH_APP")" "$(plist "$WATCH_INFO" CFBundleIdentifier)"
printf '  Embedded path: PlugIns/%s\n' "$(basename "$WATCH_APP")"

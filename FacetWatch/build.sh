#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

python3 generate_pbxproj.py
if ! command -v xcodebuild >/dev/null 2>&1; then
  echo "xcodebuild is required. Run this script on a Mac with Xcode 27 and watchOS 26 SDK." >&2
  exit 1
fi

xcodebuild -project FacetWatch.xcodeproj \
  -scheme FacetWatch \
  -destination 'generic/platform=watchOS' \
  -configuration Release \
  CODE_SIGNING_ALLOWED=NO \
  build

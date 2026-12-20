#!/usr/bin/env python3
"""Guard the combined build against cross-platform Swift module collisions."""
from pathlib import Path
import re
import sys

workflow = Path('.github/workflows/build.yml').read_text()
errors = []

# Any CONFIGURATION_BUILD_DIR override passed to xcodebuild from this workflow
# collapses iOS and watchOS products into one directory. Keep platform-specific
# locations provided by DerivedData instead.
if re.search(r'CONFIGURATION_BUILD_DIR\s*=', workflow):
    errors.append('Do not override CONFIGURATION_BUILD_DIR in the combined workflow.')
if '-derivedDataPath "$RUNNER_TEMP/WatchDerivedData"' not in workflow:
    errors.append('Standalone Watch build must use its own DerivedData directory.')
if '-derivedDataPath "$DERIVED_DATA_PATH"' not in workflow:
    errors.append('Combined workspace build must use a dedicated DerivedData directory.')
if 'Release-iphoneos/Facet.app' not in workflow:
    errors.append('IPA packaging must use the platform-specific Release-iphoneos product path.')
if 'CombinedDerivedData' not in workflow:
    errors.append('Combined DerivedData path is not declared.')

if errors:
    for error in errors:
        print(f'ERROR: {error}', file=sys.stderr)
    raise SystemExit(1)

print('Build-layout verification passed: iOS and watchOS products use isolated platform directories.')

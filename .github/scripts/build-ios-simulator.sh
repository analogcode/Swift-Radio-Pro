#!/bin/bash
set -euo pipefail

xcodebuild -version
swift --version

xcodebuild build-for-testing \
  -project SwiftRadio.xcodeproj -scheme SwiftRadio \
  -derivedDataPath "$RUNNER_TEMP/App" \
  -destination 'generic/platform=iOS Simulator' \
  -onlyUsePackageVersionsFromResolvedFile -jobs 2 \
  CODE_SIGNING_ALLOWED=NO

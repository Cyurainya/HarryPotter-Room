#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p output .build/module-cache
swiftc -swift-version 5 -parse-as-library -module-cache-path .build/module-cache Sources/MagicStudy/StudyData.swift Sources/MagicStudy/StudyStore.swift Tests/NativeChecks.swift -o output/MagicStudyChecks
output/MagicStudyChecks

#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -swift-version 6 -parse-as-library Sources/IsleCore/*.swift Tests/IsleCoreTests/Checks.swift -o .build/IsleChecks
.build/IsleChecks "$@"

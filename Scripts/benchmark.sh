#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/compare
swiftc -O -whole-module-optimization -swift-version 6 -parse-as-library Sources/IsleCore/*.swift Scripts/Benchmark.swift -o .build/compare/bench
.build/compare/bench --prepare "$@"

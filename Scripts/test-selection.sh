#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release --target IsleCore
bin=$(swift build -c release --show-bin-path)
swiftc -swift-version 6 -parse-as-library -I "$bin/Modules" "$bin"/IsleCore.build/*.swift.o \
    Sources/ClearIsle/Model.swift Sources/ClearIsle/Voyage.swift Scripts/SelectionChecks.swift -o .build/SelectionChecks
.build/SelectionChecks

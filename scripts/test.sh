#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build

for test in Tests/*Tests.swift; do
    bin=".build/$(basename "$test" .swift)"
    swiftc -parse-as-library Sources/{Connections,Hosting,Updating,Viewing}/*.swift Sources/App/MenuBarIcon.swift "$test" -o "$bin"
    "$bin"
done

#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
./Scripts/build.sh
version=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Assets/Info.plist)
output="$PWD/dist/ClearIsle-$version-$(uname -m).zip"
stage=$(mktemp -d "$PWD/.build/package.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
mkdir -p "$stage/清屿/Source"
ditto "dist/清屿.app" "$stage/清屿/清屿.app"
cp -R Assets Scripts Sources Tests LICENSE NOTICE README.md .gitignore .swift-format Package.swift "$stage/清屿/Source/"
ditto -c -k --keepParent --norsrc "$stage/清屿" "$output"
unzip -tq "$output"
ditto -x -k "$output" "$stage/check"
codesign --verify --strict --deep "$stage/check/清屿/清屿.app"
echo "$output"

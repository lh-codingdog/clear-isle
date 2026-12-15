#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
config="${1:-release}"
case "$config" in release|debug) ;; *) exit 2;; esac
swift build -c "$config"
bin=$(swift build -c "$config" --show-bin-path)
dir="dist/清屿.app/Contents"
icons=".build/AppIcon.iconset"
mkdir -p "$dir/MacOS" "$dir/Resources" "$icons"
for n in 16 32 128 256 512; do
    sips -z "$n" "$n" Assets/AppIcon.png --out "$icons/icon_${n}x${n}.png" >/dev/null
    sips -z "$((n*2))" "$((n*2))" Assets/AppIcon.png --out "$icons/icon_${n}x${n}@2x.png" >/dev/null
done
iconutil -c icns -o "$dir/Resources/AppIcon.icns" "$icons"
cp Assets/Info.plist "$dir/Info.plist"
cp Assets/*.png "$dir/Resources/"
cp LICENSE "$dir/Resources/LICENSE.txt"
cp NOTICE "$dir/Resources/NOTICE.txt"
install -m 755 "$bin/ClearIsle" "$dir/MacOS/ClearIsle"
codesign --force --sign - --timestamp=none "dist/清屿.app"
codesign --verify --deep --strict "dist/清屿.app"
echo "已构建 $PWD/dist/清屿.app"

#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
configuration="${1:-release}"
swift build --configuration "$configuration" --product StepUp
bin="$(swift build --configuration "$configuration" --show-bin-path)"
mkdir -p dist .build/StepUp.iconset
app="$PWD/dist/StepUp.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
swift Scripts/Icon.swift .build/StepUp.iconset
iconutil --convert icns .build/StepUp.iconset --output "$app/Contents/Resources/StepUp.icns"
cp Resources/Info.plist "$app/Contents/"
cp "$bin/StepUp" "$app/Contents/MacOS/StepUp"
codesign --force --sign - --timestamp=none "$app"
codesign --verify --strict "$app"
echo "$app"

#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
xcodebuild -project Beebo.xcodeproj -scheme Beebo -configuration Release \
    -destination 'generic/platform=macOS' -derivedDataPath .build \
    CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM='' \
    ONLY_ACTIVE_ARCH=NO ARCHS='arm64 x86_64' build
app=.build/Build/Products/Release/Beebo.app
codesign --force --sign - --timestamp=none --options runtime --entitlements Beebo.entitlements "$app"
codesign --verify --deep --strict "$app"
echo "$app"

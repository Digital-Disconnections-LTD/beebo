#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app="${1:?provide a Release build of Beebo.app}"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
target="$work/Preview.app"
ditto "$app" "$target"
bash Tests/fixtures.sh "$work"
cp "$work/"*.wav "$target/Contents/Resources/"
plutil -replace CFBundleIdentifier -string com.digitaldisconnections.beebo.previews "$target/Contents/Info.plist"
sources=()
while IFS= read -r -d '' path; do sources+=("$path"); done < <(find App Engine -name '*.swift' ! -name BeeboApp.swift -print0)
xcrun swiftc -target "$(uname -m)-apple-macosx15.0" -swift-version 6 "${sources[@]}" Tests/Preview.swift -o "$target/Contents/MacOS/Beebo"
codesign --force -s "${BEEBO_SIGN:--}" --options runtime --entitlements Beebo.entitlements --timestamp=none "$target"
"$target/Contents/MacOS/Beebo" "${@:2}"
echo "$HOME/Library/Containers/com.digitaldisconnections.beebo.previews/Data/Library/Application Support/Previews"

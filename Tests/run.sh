#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
build=$(mktemp -d)
trap 'rm -rf "$build"' EXIT
models="${1:-Models}"
fixtures="${2:-$build}"
if [[ $# -lt 2 ]]; then bash Tests/fixtures.sh "$fixtures"; fi
compile() {
    local name=$1
    shift
    xcrun swiftc -target "$(uname -m)-apple-macosx15.0" -swift-version 6 -warnings-as-errors -O "$@" "Tests/${name}Checks.swift" -o "$build/$name"
}
check() {
    compile "$@"
    "$build/$1"
}
check Text App/TextTools/*.swift
check Export App/Export/*.swift
check History App/History/*.swift
check AudioFile App/AudioFileStream.swift
check Delivery App/Delivery/*.swift
check Shortcut App/Shortcuts/*.swift
if [[ ${BEEBO_CARBON_TEST:-0} = 1 ]]; then "$build/Shortcut" --carbon; fi
check Device App/Devices/*.swift Engine/{Recorder,Whistle,Audio}.swift App/Export/*.swift
sources=()
while IFS= read -r -d '' path; do sources+=("$path"); done < <(find App Engine -name '*.swift' ! -name BeeboApp.swift -print0)
compile Studio "${sources[@]}"
"$build/Studio" "$models" "$fixtures/en.wav" "$fixtures/es.wav"

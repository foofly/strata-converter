#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app="Strata Converter.app"
mkdir -p "$app/Contents/MacOS"
cp Info.plist "$app/Contents/"
swiftc -O -parse-as-library -module-cache-path "$PWD/build-cache" Converter.swift -o "$app/Contents/MacOS/Converter"
codesign --force --sign - "$app"
codesign --verify "$app"

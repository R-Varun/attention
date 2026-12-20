#!/bin/bash
# Package just the locally signed bundle. No personal data, build logs or signing credentials.
set -euo pipefail
cd "$(dirname "$0")/.."
app=dist/Attention.app
contents="$app/Contents"
plutil -lint "$contents/Info.plist"
test -x "$contents/MacOS/Attention"
test -x "$contents/MacOS/attention-mcp"
test -s "$contents/Resources/Assets.car"
test -s "$contents/Resources/Attention.icns"
codesign --verify --deep --strict "$app"

scratch="$(mktemp -d "$PWD/dist/verify.XXXXXXXX")"
trap 'rm -rf "$scratch"' EXIT
ditto -c -k --keepParent "$app" "$scratch/Attention.zip"
ditto -x -k "$scratch/Attention.zip" "$scratch/extracted"
codesign --verify --deep --strict "$scratch/extracted/Attention.app"
mv "$scratch/Attention.zip" dist/Attention.zip
echo "Verified dist/Attention.zip"

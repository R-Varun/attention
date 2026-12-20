#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
configuration="${1:-release}"
swift build -c "$configuration" --product Attention
swift build -c "$configuration" --product attention-mcp
bin="$(swift build -c "$configuration" --show-bin-path)"
app="$PWD/dist/Attention.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
install -m 755 "$bin/Attention" "$app/Contents/MacOS/Attention"
install -m 755 "$bin/attention-mcp" "$app/Contents/MacOS/attention-mcp"
codesign --force --sign - "$app/Contents/MacOS/attention-mcp"
cp scripts/Info.plist "$app/Contents/"
# Icon Composer supplies the native icon stack. Preserve all ten ICNS sizes for fallback readers.
xcrun actool Artwork/Attention.icon --compile "$app/Contents/Resources" \
    --app-icon Attention --output-partial-info-plist .build/Attention-icons.plist \
    --output-format human-readable-text --target-device mac --platform macosx \
    --minimum-deployment-target 26.0 --development-region en \
    --enable-on-demand-resources NO --notices --warnings --errors
test -s "$app/Contents/Resources/Assets.car"
swift scripts/icon.swift "$PWD/.build/Attention.iconset"
iconutil -c icns .build/Attention.iconset -o "$app/Contents/Resources/Attention.icns"
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
# Let Finder invalidate its icon cache when replacing an older build.
touch "$app"
printf '%s\n' "$app"

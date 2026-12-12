#!/bin/sh
set -eu
cd "$(dirname "$0")"
bundle="$PWD/build/General Usage Visualizer.app"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources"
arch="$(uname -m)"
swiftc -target "$arch-apple-macosx13.0" -module-cache-path "$PWD/build/module-cache" -O core/overlay/*.swift core/settings/*.swift providers/codex/*.swift -o "$bundle/Contents/MacOS/GeneralUsageVisualizer"
cp core/overlay/overlay.* core/animation/*.js core/settings/*.js providers/codex/pane.js assets/*/*.png "$bundle/Contents/Resources/"
cp Info.plist "$bundle/Contents/Info.plist"
printf APPL???? > "$bundle/Contents/PkgInfo"
# Keep the code identity stable across rebuilds (default ad-hoc identity is the cdhash,
# which changes every build and makes macOS drop the Accessibility grant).
codesign --force --sign - -r='designated => identifier "local.general-usage-visualizer.community"' "$bundle"
printf '%s\n' "$bundle"

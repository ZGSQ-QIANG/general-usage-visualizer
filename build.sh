#!/bin/sh
set -eu
cd "$(dirname "$0")"
bundle="$PWD/build/General Usage Visualizer.app"
mkdir -p build/module-cache "$bundle/Contents/MacOS" "$bundle/Contents/Resources"
target="$(uname -m)-apple-macosx13.0"
helper="$bundle/Contents/MacOS/LayoutPipe"
# Embed the fixed geometry script so a replaced resource cannot change CDP commands.
printf 'let script = String(decoding: Data(base64Encoded: "%s")!, as: UTF8.self)\n' "$(base64 < providers/codex/pane.js | tr -d '\n')" > build/Geometry.swift
sed -i '' '1i\
import Foundation
' build/Geometry.swift
swiftc -target "$target" -module-cache-path "$(cd build/module-cache && pwd -P)" -O providers/codex/helper/main.swift providers/codex/Trust.swift build/Geometry.swift -o "$helper"
codesign --force --sign - "$helper"
printf 'let helperDigest = "%s"\n' "$(shasum -a 256 "$helper" | cut -d' ' -f1)" > build/Digest.swift
swiftc -target "$target" -module-cache-path "$(cd build/module-cache && pwd -P)" -O core/overlay/*.swift core/settings/*.swift providers/codex/*.swift build/Digest.swift -o "$bundle/Contents/MacOS/GeneralUsageVisualizer"
rm -f "$bundle/Contents/Resources/pane.js"
cp -X core/overlay/overlay.* core/animation/*.js core/settings/*.js assets/*/*.png "$bundle/Contents/Resources/"
cp -X Info.plist "$bundle/Contents/Info.plist"
printf 'APPL????' > "$bundle/Contents/PkgInfo"
xattr -dr com.apple.FinderInfo "$bundle" 2>/dev/null || true
xattr -dr com.apple.ResourceFork "$bundle" 2>/dev/null || true
codesign --force --sign - "$bundle"
printf '%s\n' "$bundle"

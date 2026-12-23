#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Build the launcher only. No games, user settings or WinMac binaries are copied.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd -P)
root=$(cd "$here/.." && pwd -P)
cd "$here"
out="$here/build"
mkdir -p "$out/.staging.noindex"
build=$(mktemp -d "$out/.staging.noindex/release.XXXXXXXX")
app="$build/Silvex.app"
res="$app/Contents/Resources"
bin="$app/Contents/MacOS/Silvex"
mkdir -p "$res" "$(dirname "$bin")"
cp Info.plist "$app/Contents/"
mkdir "$res/Assets"
cp Assets/* "$res/Assets/"
cp "$root/Play Silvex.command" "$root/wasd.patch" "$root/wasd-v1.1.patch" "$root/shader-progress.patch" "$root/managed.patch" "$root/studio.patch" "$root/metal-cache.patch" "$root/performance.patch" "$root/audio.patch" "$root/smooth.patch" "$root/install.zsh" "$root/NOTICE" "$root/LICENSE" "$res/"
swiftc -O -parse-as-library -swift-version 5 -target arm64-apple-macos15.0 \
    -module-cache-path "$out/ModuleCache" \
    App.swift AppInstall.swift Updates.swift Profiles.swift Performance.swift PerformanceView.swift Controllers.swift Studio.swift Core.swift Installer.swift Shaders.swift Store.swift SetupProgress.swift ProgressViews.swift Artwork.swift Style.swift ShaderViews.swift Dashboard.swift HomePage.swift ControlsPage.swift SetupPage.swift -o "$bin"
"$bin" --artwork "$build/previews"
iconutil -c icns "$build/previews/Silvex.iconset" -o "$res/Silvex.icns"
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - --timestamp=none "$app"
codesign --verify --deep --strict "$app"
printf 'Built %s\n' "$app"
if [[ ${1:-} == --dmg ]]; then
    mkdir "$build/disk"
    ditto --noextattr --norsrc "$app" "$build/disk/Silvex.app"
    cat > "$build/disk/Install Silvex.txt" <<'INSTRUCTIONS'
Quit any running game and Silvex. Double-click Silvex in this window.
Choose Install for a new setup or Replace to update the existing app in place.
Eject the disk image after the installed launcher opens.
Your game files and saves stay where they are.
INSTRUCTIONS
    version=$(plutil -extract CFBundleShortVersionString raw -o - "$app/Contents/Info.plist")
    dmg="$build/Silvex-$version-arm64.dmg"
    hdiutil create -volname Silvex -srcfolder "$build/disk" -fs HFS+ -format UDZO "$dmg"
    hdiutil verify "$dmg"
    (cd "$build" && shasum -a 256 "$(basename "$dmg")" > SHA256SUMS.txt)
fi

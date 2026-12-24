#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
tmp=$(mktemp -d "$PWD/build/test.XXXXXXXX")
trap 'rm -rf -- "$tmp"' EXIT
swiftc -parse-as-library -swift-version 5 -target arm64-apple-macos15.0 \
  -module-cache-path "$PWD/build/ModuleCache" Profiles.swift Performance.swift SetupProgress.swift AppInstall.swift Core.swift Installer.swift Shaders.swift Store.swift Language.swift OpenApps.swift Tests/Checks.swift -o "$tmp/check"
"$tmp/check" "$tmp"

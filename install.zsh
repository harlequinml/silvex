#!/bin/zsh -f
# SPDX-License-Identifier: GPL-3.0-or-later
# Build a private copy of WinMac. This script never accepts or runs a game.
set -euo pipefail
umask 077
here=${0:A:h}
pin=c5e5aa9f6ff596ead3bf9637c83151fe4a88ffa1
parent="$HOME/Library/Application Support/Silvex/Engines"
root="$parent/WinMac-1.2"
patches=("$here/wasd.patch" "$here/shader-progress.patch" "$here/managed.patch")
export GIT_TERMINAL_PROMPT=0 HOMEBREW_NO_AUTO_UPDATE=1
export PATH="/opt/homebrew/opt/rustup/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin"
step() { print -r -- "SX_STEP $*" }
fail() { print -ru2 -- "$*"; exit 1 }
need() { print -ru2 -- "SX_ACTION $1"; fail "$2" }
[[ $# == 0 || ( $# == 1 && $1 == --prepare ) ]] || fail 'Unexpected setup argument.'
step "Checking this Mac"
[[ $(uname -m) == arm64 && ${$(sw_vers -productVersion)%%.*} -ge 15 ]] || fail 'Use Apple Silicon with macOS 15 or later.'
xcode-select -p >/dev/null 2>&1 || need tools 'Install the Command Line Tools, then retry setup.'
for dir in "${parent:h}" "$parent" "$root" "$HOME/Library/Caches/silvex-wine-12"; do
  [[ ! -L "$dir" ]] || fail 'A setup folder is a symbolic link. Choose a separate WinMac installation.'
done
mkdir -p "$parent"
zmodload zsh/system
lock="$parent/.setup-12.lock"
[[ ! -L "$lock" ]] || fail 'Invalid lock file.'
: >> "$lock"
zsystem flock -t 0 -f fd "$lock" || fail 'Another Silvex setup is already running.'
if [[ -e "$root" ]]; then
  [[ -d "$root/.git" && ! -L "$root/.git" && -f "$root/.silvex-managed" && ! -L "$root/target" &&
     $(git -C "$root" rev-parse HEAD) == "$pin" ]] || fail 'Unexpected installation in Engines/WinMac-1.2. Move it aside or choose a separate installation.'
fi
if [[ ${1:-} != --prepare ]]; then
  arch -x86_64 /usr/bin/true 2>/dev/null || need rosetta 'Install Rosetta from Apple, then retry setup.'
  [[ -x /opt/homebrew/bin/brew ]] || need brew 'Install Homebrew for Apple Silicon, then retry setup.'
  if [[ ! -x "$root/target/wine-cx/bin/wine" ]]; then
    free_kb=$(df -Pk "$parent" | awk 'NR == 2 {print $4}')
    (( free_kb >= 15 * 1024 * 1024 )) || fail 'Free at least 15 GB on your startup disk, then retry setup.'
  fi
  if [[ ! -d "$root/target/wine-cx/lib/external/D3DMetal.framework" ]]; then
    [[ -f "${GPTK_DMG:-}" && "${GPTK_DMG:e:l}" == dmg ]] ||
      need toolkit 'Choose the Game Porting Toolkit disk image from Apple, then retry setup.'
  fi
fi
if [[ ! -e "$root" ]]; then
  step "Downloading WinMac"
  tmp=$(mktemp -d "$parent/.stage.XXXXXXXX")
  trap 'if [[ -n ${tmp:-} && -d $tmp ]]; then /bin/rm -rf -- "$tmp"; fi' EXIT
  git init --quiet "$tmp"
  git -C "$tmp" fetch --quiet --depth=1 https://github.com/Dhwaj1108/WinMac-16GB.git "$pin" ||
    fail 'Could not download the pinned WinMac source from GitHub. Check your connection and retry.'
  git -C "$tmp" checkout --quiet --detach "$pin"
  step "Applying controls and graphics patches"
  git -C "$tmp" apply --check --whitespace=error "${patches[@]}"
  git -C "$tmp" apply "${patches[@]}"
  git -C "$tmp" apply --whitespace=error "$here/studio.patch"
  touch "$tmp/.silvex-managed"
  mv "$tmp" "$root"
  tmp=''
fi
# Reconstruct the expected tree from the pin on every retry, without
# overwriting a modified checkout or discarding a partially built runtime.
step "Verifying WinMac source"
(
  cd "$root"
  scratch=$(mktemp -d "$parent/.verify.XXXXXXXX")
  trap '/bin/rm -rf -- "$scratch"' EXIT
  export GIT_INDEX_FILE="$scratch/index"
  git read-tree "$pin"
  git apply --cached "${patches[@]}"
  # A v1.2 upgrade reuses the same Wine prefix and saves. Only patch a tree
  # matching the exact, reconstructed v1.2 source. Never reset local changes.
  if git diff --quiet --; then
    step "Updating controller and performance support"
    git apply --check --whitespace=error "$here/studio.patch"
    git apply "$here/studio.patch"
  fi
  git apply --cached "$here/studio.patch"
  # Upgrade both 1.2 and 2.0 in place. Do not touch a customized engine.
  if git diff --quiet --; then
    step "Updating the Metal shader cache"
    git apply --check --whitespace=error "$here/metal-cache.patch"
    git apply "$here/metal-cache.patch"
  fi
  git apply --cached "$here/metal-cache.patch"
  if git diff --quiet --; then
    step "Adding frame timing support"
    git apply --check --whitespace=error "$here/performance.patch"
    git apply "$here/performance.patch"
  fi
  git apply --cached "$here/performance.patch"
  # These are Wine patches, so blank context lines end in a space.
  wine=(tools/macos/patches/{coreaudio-output-cushion,ntdll-timed-wait-yield}.patch)
  if git diff --quiet -- && [[ ! -e "$wine[1]" && ! -e "$wine[2]" ]]; then
    step "Adding smooth audio support"
    git apply --check "$here/audio.patch"
    git apply --whitespace=nowarn "$here/audio.patch"
  fi
  git apply --cached --whitespace=nowarn "$here/audio.patch"
  if git diff --quiet --; then
    step "Adding 60 Hz frame generation"
    git apply --check --whitespace=error "$here/smooth.patch"
    git apply "$here/smooth.patch"
  fi
  git apply --cached "$here/smooth.patch"
  git diff --quiet -- || fail 'WinMac source changed. Move Engines/WinMac-1.2 aside before reinstalling.'
)
[[ ${1:-} != --prepare ]] || exit 0
cd "$root"
# Upstream setup decides when to rebuild from the DLL timestamp. Force a
# refresh when an earlier, interrupted setup left an old Unix bridge behind.
bridge="target/metal/x86_64-unix/winmac_metal.so"
if [[ ! -f "$bridge" ]] || ! LC_ALL=C /usr/bin/grep -aqF 'SILVEX_FG60' "$bridge"; then
  touch tools/macos/metal-bridge.sh
fi
step "Installing build tools"
./setup.sh
step "Checking the finished build"
LC_ALL=C /usr/bin/grep -aqF 'SILVEX_PRESENT_HZ' "$bridge" || fail 'Metal frame timing support failed to build.'
LC_ALL=C /usr/bin/grep -aqF 'SILVEX_FG60' "$bridge" || fail '60 Hz frame generation failed to build.'
LC_ALL=C /usr/bin/grep -aqF 'SILVEX_AUDIO_CUSHION_MS' target/wine-cx/lib/wine/x86_64-unix/winecoreaudio.so &&
  LC_ALL=C /usr/bin/grep -aqF 'SILVEX_WAIT_YIELD' target/wine-cx/lib/wine/x86_64-unix/ntdll.so || fail 'Smooth audio support failed to build.'
WINMAC_ROOT="$root" /bin/zsh -f "$here/Play Silvex.command" --check-runtime
touch "$root/.silvex-ready" "$root/.silvex-studio" "$root/.silvex-metal-ir" "$root/.silvex-timing" "$root/.silvex-audio" "$root/.silvex-smooth"

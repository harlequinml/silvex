#!/bin/zsh -f
# SPDX-License-Identifier: GPL-3.0-or-later
# Build a private copy of WinMac. This script never accepts or runs a game.
set -euo pipefail
umask 077
here=${0:A:h}
source "$here/stack.zsh"
pin=$stack_base
parent="$HOME/Library/Application Support/Silvex/Engines"
root="$parent/WinMac-1.2"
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
  git -C "$tmp" apply --whitespace=error "$here/managed.patch"
  # audio.patch holds two Wine patches, whose blank context lines end in a space.
  for name in $stack_order; do git -C "$tmp" apply --whitespace=nowarn "$here/$name.patch"; done
  touch "$tmp/.silvex-managed"
  mv "$tmp" "$root"
  tmp=''
fi
# Rebuild the expected source from the pin on every retry. A source an earlier Silvex left behind is
# updated in place, so Wine, saves and finished shaders stay. Anything else is never overwritten.
step "Verifying WinMac source"
scratch=$(mktemp -d "$parent/.verify.XXXXXXXX")
trap '/bin/rm -rf -- "${scratch:-}"; if [[ -n ${tmp:-} && -d $tmp ]]; then /bin/rm -rf -- "$tmp"; fi' EXIT
stack_scan "$root" "$scratch/before" || fail 'Could not read the WinMac source.'
changed='WinMac source changed. Move Engines/WinMac-1.2 aside before reinstalling.'
# What Silvex changes in WinMac beside the seven patches.
(
  export GIT_INDEX_FILE="$scratch/rest"
  git -C "$root" read-tree "$pin"
  git -C "$root" apply --cached "$here/managed.patch"
  others=(${(f)"$(git -C "$root" diff --name-only --)"})
  others=(${others:|stack_files})
  (( $#others == 0 ))
) || fail "$changed"
case "$stack_state" in
  current) ;;
  earlier|partial)
    step "Updating the engine source"
    (
      export GIT_INDEX_FILE="$scratch/new"
      git -C "$root" read-tree "$pin"
      for name in $stack_order; do git -C "$root" apply --cached --whitespace=nowarn "$here/$name.patch"; done
      git -C "$root" checkout-index --force -- $stack_files
    )
    stack_scan "$root" "$scratch/after"
    [[ "$stack_state" == current ]] || fail "$changed" ;;
  *) fail "$changed" ;;
esac
[[ ${1:-} != --prepare ]] || exit 0
cd "$root"
# Upstream setup decides when to rebuild from the DLL timestamp. Force a
# refresh when an earlier, interrupted setup left an old Unix bridge behind.
bridge="target/metal/x86_64-unix/winmac_metal.so"
if [[ ! -f "$bridge" ]] || ! LC_ALL=C /usr/bin/grep -aqF 'silvex.samples' "$bridge"; then
  touch tools/macos/metal-bridge.sh
fi
step "Installing build tools"
./setup.sh
step "Checking the finished build"
LC_ALL=C /usr/bin/grep -aqF 'SILVEX_PRESENT_HZ' "$bridge" || fail 'Metal frame timing support failed to build.'
LC_ALL=C /usr/bin/grep -aqF 'SILVEX_FG60' "$bridge" || fail '60 Hz frame generation failed to build.'
LC_ALL=C /usr/bin/grep -aqF 'silvex.samples' "$bridge" || fail 'Steadier frames failed to build.'
LC_ALL=C /usr/bin/grep -aqF 'SILVEX_AUDIO_CUSHION_MS' target/wine-cx/lib/wine/x86_64-unix/winecoreaudio.so &&
  LC_ALL=C /usr/bin/grep -aqF 'SILVEX_WAIT_YIELD' target/wine-cx/lib/wine/x86_64-unix/ntdll.so || fail 'Smooth audio support failed to build.'
WINMAC_ROOT="$root" /bin/zsh -f "$here/Play Silvex.command" --check-runtime
touch "$root/.silvex-ready" "$root/.silvex-studio" "$root/.silvex-metal-ir" "$root/.silvex-timing" "$root/.silvex-audio" "$root/.silvex-smooth" "$root/.silvex-steady"

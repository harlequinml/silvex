#!/bin/zsh -f
# SPDX-License-Identifier: GPL-3.0-or-later
# Install the ready-built engine that comes inside Silvex. This script never accepts or runs a game.
set -euo pipefail
umask 077
here=${0:A:h}
parent="$HOME/Library/Application Support/Silvex/Engines"
root="$parent/WinMac-1.3"
older="$parent/WinMac-1.2" # the engine before this one, only read
wine="$root/target/wine-cx"
prefix="$root/target/wineprefix-play"
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
zmodload zsh/system
zmodload zsh/zselect
step() { print -r -- "SX_STEP $*" }
percent() { print -r -- "SX_PERCENT $1" }
fail() { print -ru2 -- "$*"; exit 1 }
need() { print -ru2 -- "SX_ACTION $1"; fail "$2" }
[[ $# == 0 ]] || fail 'Unexpected setup argument.'
step "Checking this Mac"
percent 0
typeset -A facts
while IFS='=' read -r key value; do facts[$key]=$value; done < "$here/Engine.txt"
[[ "$facts[files]" == <1-> && "$facts[macos]" == <1->.<0-> && "$facts[sha256]" =~ '^[0-9a-f]{64}$' ]] ||
  fail 'Reinstall Silvex. Its engine details are missing.'
autoload -Uz is-at-least
[[ $(uname -m) == arm64 ]] || fail 'Use a Mac with Apple Silicon.'
is-at-least "$facts[macos]" "$(sw_vers -productVersion)" || fail "The ready-built engine needs macOS $facts[macos] or later."
arch -x86_64 /usr/bin/true 2>/dev/null || need rosetta 'Install Rosetta from Apple, then try again.'
for dir in "${parent:h}" "$parent" "$root" "$root/target" "$wine" "$prefix"; do
  [[ ! -L "$dir" ]] || fail 'A setup folder is a symbolic link. Move Engines/WinMac-1.3 aside, then try again.'
done
mkdir -p "$parent"
lock="$parent/.setup-13.lock"
[[ ! -L "$lock" ]] || fail 'Invalid lock file.'
: >> "$lock"
zsystem flock -t 0 -f fd "$lock" || fail 'Another Silvex setup is already running.'
[[ ! -e "$root" || -f "$root/.silvex-prebuilt" ]] ||
  fail 'Engines/WinMac-1.3 holds an engine that was built on this Mac. Move it aside before you install the ready-built one.'
framework="$wine/lib/external/D3DMetal.framework"
# The mark alone is not enough: without the framework itself, Apple's files are added again.
apple=0
[[ ! -e "$wine/.apple-added" || ! -d "$framework" ]] || apple=1
inherit=0
[[ ! -d "$older/target/wine-cx/lib/external/D3DMetal.framework" || -L "$older" || -f "${GPTK_DMG:-}" ]] || inherit=1
if (( ! apple && ! inherit )); then
  [[ -f "${GPTK_DMG:-}" && "${GPTK_DMG:e:l}" == dmg ]] ||
    need toolkit 'Choose the Game Porting Toolkit disk image from Apple, then try again.'
fi
free_kb=$(df -Pk "$parent" | awk 'NR == 2 {print $4}')
(( free_kb >= 2 * 1024 * 1024 )) || fail 'Free at least 2 GB on your startup disk, then try again.'

step "Checking the engine"
[[ $(shasum -a 256 < "$here/Engine.tar.xz") == "$facts[sha256]  -" ]] || fail 'The engine inside Silvex is damaged. Download Silvex again.'
percent 5

step "Unpacking the engine"
mkdir -p "$root"
/bin/rm -f "$root/.silvex-ready"
# The version is written last. Until then Silvex sees an engine that still has to be finished.
print -r -- incomplete > "$root/.silvex-prebuilt"
(( apple )) || /bin/rm -f "$wine/.apple-added"
# macOS already asked about Silvex, and this archive is sealed inside it and was checked above.
# Through a pipe, tar does not put the app's download flag on each file, which would stop Wine.
count=0 last=5
/bin/cat "$here/Engine.tar.xz" | /usr/bin/tar -xvJf - -C "$root" 2>&1 | while IFS= read -r line; do
  case "$line" in
    x\ *) ;;
    *) print -ru2 -- "$line"; continue ;;
  esac
  (( count += 1 ))
  now=$(( 5 + 55 * count / facts[files] ))
  if (( now > last && now <= 60 )); then last=$now; percent $now; fi
done
percent 60

if (( ! apple && inherit )); then
  step "Adding Apple graphics"
  # The same files the toolkit's disk image holds, from the engine they were already added to.
  from="$older/target/wine-cx/lib"
  mkdir -p "$wine/lib/external"
  /bin/cp -cRp "$from/external/" "$wine/lib/external/" 2>/dev/null || ditto "$from/external" "$wine/lib/external" ||
    fail 'Copying Apple graphics from the earlier engine failed. Check your free space, then try again.'
  for name in d3d10 d3d11 d3d12 d3d12core dxgi nvapi64 nvngx-on-metalfx; do
    for file in wine/x86_64-unix/$name.so wine/x86_64-windows/$name.dll; do
      [[ ! -e "$from/$file" ]] || /bin/cp -RpP "$from/$file" "$wine/lib/$file" ||
        fail 'Copying Apple graphics from the earlier engine failed. Check your free space, then try again.'
    done
  done
  : > "$wine/.apple-added"
elif (( ! apple )); then
  step "Adding Apple graphics"
  outer=$(mktemp -d); inner=$(mktemp -d)
  unmount() {
    hdiutil detach -quiet "$inner" 2>/dev/null || true
    hdiutil detach -quiet "$outer" 2>/dev/null || true
    rmdir "$inner" "$outer" 2>/dev/null || true
  }
  trap unmount EXIT
  trap 'exit 1' INT TERM HUP
  hdiutil attach -quiet -nobrowse -readonly -mountpoint "$outer" "$GPTK_DMG" ||
    need toolkit "macOS could not open ${GPTK_DMG:t}. Download it again from Apple."
  percent 65
  evaluation=("$outer"/Evaluation*.dmg(N))
  (( $#evaluation )) || need toolkit "${GPTK_DMG:t} is not the Game Porting Toolkit. Choose the .dmg named Game_Porting_Toolkit."
  hdiutil attach -quiet -nobrowse -readonly -mountpoint "$inner" "$evaluation[1]" ||
    need toolkit "macOS could not open ${evaluation[1]:t}. Download the toolkit again from Apple."
  [[ -d "$inner/redist/lib/external/D3DMetal.framework" ]] ||
    need toolkit "${GPTK_DMG:t} has no D3DMetal. Download the newest Game Porting Toolkit."
  percent 70
  ditto "$inner/redist/lib/" "$wine/lib/" || fail 'Copying from the Game Porting Toolkit failed. Check your free space, then try again.'
  : > "$wine/.apple-added"
  unmount
  trap - EXIT INT TERM HUP
fi
[[ -d "$framework" ]] || fail 'The Apple graphics files are missing. Choose the toolkit again in Setup.'
percent 75

# Wine makes its Windows folder the first time it runs. Saves live there, so an existing one is kept.
step "Starting Wine for the first time"
log=$(mktemp)
fresh=1
[[ ! -d "$prefix" ]] || fresh=0
"$root/tools/macos/winmac.sh" --version > "$log" 2>&1 &
job=$!
trap 'kill -TERM $job 2>/dev/null; /bin/rm -f -- "$log"' EXIT
trap 'exit 1' INT TERM HUP
expected=1020 # files in a new Windows folder
while kill -0 $job 2>/dev/null; do
  if (( fresh )) && [[ -d "$prefix" ]]; then
    count=$(find "$prefix" 2>/dev/null | wc -l || true)
    now=$(( 75 + 22 * count / expected ))
    percent $(( now < 97 ? now : 97 ))
  fi
  zselect -t 50 || true
done
wait $job || { cat "$log" >&2; fail 'Wine did not start. Try again, or see the setup guide.' }
/bin/rm -f -- "$log"
trap - EXIT INT TERM HUP
percent 97

step "Checking the finished engine"
touch "$root/.silvex-managed" "$root/.silvex-studio" "$root/.silvex-metal-ir" "$root/.silvex-timing" "$root/.silvex-audio" "$root/.silvex-smooth"
WINMAC_ROOT="$root" /bin/zsh -f "$here/Play Silvex.command" --check-runtime
print -r -- "$facts[version]" > "$root/.silvex-prebuilt"
touch "$root/.silvex-ready"
percent 100

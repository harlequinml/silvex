#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Test the real preset handoff in a temporary checkout without starting Wine.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd -P)
launcher="$here/Play Silvex.command"
pin=c5e5aa9f6ff596ead3bf9637c83151fe4a88ffa1
source_dir=${WINMAC_ROOT:-"$here/../WinMac-16GB"}
tmp=$(mktemp -d "${TMPDIR:-/tmp}/wasd-check.XXXXXXXX")
tmp=$(cd "$tmp" && pwd -P)
trap 'rm -rf -- "$tmp"' EXIT
export WINMAC_ROOT="$tmp/WinMac-16GB"
git clone --quiet --no-hardlinks --no-checkout -- "$source_dir" "$WINMAC_ROOT"
git -C "$WINMAC_ROOT" checkout --quiet --detach "$pin"
if "$launcher" --check >/dev/null 2>&1; then
  echo 'Unpatched tree was accepted' >&2
  exit 1
fi
order=(wasd shader-progress studio metal-cache performance audio smooth)
says() { "$launcher" --check > "$tmp/said" 2>&1 || true; grep -q -- "$1" "$tmp/said" || { echo "Expected: $1" >&2; exit 1; }; }
says 'no Silvex patches yet'
for p in "${order[@]}"; do
  git -C "$WINMAC_ROOT" apply --check --whitespace=nowarn "$here/$p.patch"
  git -C "$WINMAC_ROOT" apply --whitespace=nowarn "$here/$p.patch"
  case "$p" in
    wasd) says 'Only the keyboard patch' ;;
    smooth) says 'Patch and profiles checked' ;;
    *) if "$launcher" --check >/dev/null 2>&1; then echo "Accepted without the patches after $p" >&2; exit 1; fi ;;
  esac
done
# Every patched file counts, the ones only audio.patch and smooth.patch touch too.
for f in $(git -C "$WINMAC_ROOT" diff --name-only) tools/macos/patches/coreaudio-output-cushion.patch tools/macos/patches/ntdll-timed-wait-yield.patch; do
  cp -p "$WINMAC_ROOT/$f" "$tmp/kept"
  echo >> "$WINMAC_ROOT/$f"
  if "$launcher" --check >/dev/null 2>&1; then echo "An edited $f was accepted" >&2; exit 1; fi
  cp -p "$tmp/kept" "$WINMAC_ROOT/$f"
done
# The documented way back leaves stock WinMac, and the patches go in again.
for p in smooth audio performance metal-cache studio shader-progress wasd; do git -C "$WINMAC_ROOT" apply --reverse --whitespace=nowarn "$here/$p.patch"; done
[[ -z $(git -C "$WINMAC_ROOT" status --porcelain) ]]
for p in "${order[@]}"; do git -C "$WINMAC_ROOT" apply --whitespace=nowarn "$here/$p.patch"; done
"$launcher" --check
if "$launcher" --check-runtime >/dev/null 2>&1; then
  echo 'Missing runtime was accepted' >&2
  exit 1
fi
printf 'K\n\n' | "$launcher" > "$tmp/menu"
grep -q 'W gas' "$tmp/menu"
# Check the same layouts used for a standard Terminal and a vertical recording.
/usr/bin/python3 -I -B - "$here/menu.py" <<'PY'
import runpy
import sys

menu = runpy.run_path(sys.argv[1])
for cols, rows in [(80, 24), (42, 37), (35, 18)]:
    for selected in range(6):
        width, lines = menu["layout"](cols, rows, selected, preview=True)
        assert all(sum(len(piece[0]) for piece in line) <= width for line in lines)
        frame = menu["frame"](cols, rows, selected, False, True, False)
        assert "PREVIEW" in frame and "Launch" not in frame
        for name in ("Native 40", "Smooth", "Quality", "Low Memory", "Detail"):
            assert name in frame
PY
# Replace the last build/launch step in the throwaway copy. Keep the two
# upstream preset scripts intact so the check catches unwanted overrides.
mkdir -p "$WINMAC_ROOT/target/wine-cx/bin" "$WINMAC_ROOT/target/metal/x86_64-windows"
mkdir -p "$tmp/Local Folder"
touch "$WINMAC_ROOT/target/metal/x86_64-windows/winmac_metal.dll" "$tmp/Local Folder/Test.exe"
printf '#!/bin/sh\nexit 99\n' > "$WINMAC_ROOT/target/wine-cx/bin/wine"
chmod +x "$WINMAC_ROOT/target/wine-cx/bin/wine"
mkdir -p "$WINMAC_ROOT/target/metal/x86_64-unix" "$WINMAC_ROOT/target/x86_64-pc-windows-gnullvm/release"
touch "$WINMAC_ROOT/target/metal/x86_64-unix/winmac_metal.so" "$WINMAC_ROOT/target/x86_64-pc-windows-gnullvm/release/winmac.exe"
if "$launcher" --check-runtime >/dev/null 2>&1; then echo 'An old bridge was accepted' >&2; exit 1; fi
bridge="$WINMAC_ROOT/target/metal/x86_64-unix/winmac_metal.so"
printf 'silvex.samples SILVEX_BINARY_ARCHIVE' > "$bridge"
if "$launcher" --check-runtime >/dev/null 2>&1; then echo 'Wine without the audio patches was accepted' >&2; exit 1; fi
mkdir -p "$WINMAC_ROOT/target/wine-cx/lib/wine/x86_64-unix"
printf 'SILVEX_AUDIO_CUSHION_MS' > "$WINMAC_ROOT/target/wine-cx/lib/wine/x86_64-unix/winecoreaudio.so"
printf 'SILVEX_WAIT_YIELD' > "$WINMAC_ROOT/target/wine-cx/lib/wine/x86_64-unix/ntdll.so"
"$launcher" --check-runtime
cat > "$WINMAC_ROOT/tools/macos/winmac.sh" <<'STUB'
#!/bin/bash
set -eu
[[ "$#" == 5 && "$1" == run && "$2" == --execute && "$3" == "$WINMAC_GAME_DIR\\Test.exe" ]]
[[ "$4" == --console && "$5" == series-s && "$WINMAC_KEYMAP" == pc && -z "$WINMAC_KEYS" ]]
[[ "$WINMAC_OUTPUT" == "$WINMAC_OUTPUT_SIZE" && "$SILVEX_AUDIO_CUSHION_MS" == "${EXPECT_CUSHION:-60}" ]]
[[ "$WINMAC_AUDIO_PRIORITY$WINMAC_APU_ASYNC$WINMAC_DSP_ASYNC" == "${EXPECT_AUDIO:-111}" && -z "${WINMAC_AUDIO_RT:-}" ]]
[[ "$WINMAC_SET" == 16gb && "$WINMAC_OUTPUT" == "${EXPECT_OUTPUT:-1920x1080}" && "$WINMAC_METAL_PRESENT_FILTER" == linear ]]
if [[ "${TEST_SPEED:-0}" == 1 ]]; then
  [[ "$WINMAC_DRAW_SCALE" == 0.33 && "$WINMAC_TRAFFIC_DENSITY" == 0.15 && "$WINMAC_CROWD_DENSITY" == 0.15 ]]
  [[ "$WINMAC_METALFX_FG" == 0 && "$SILVEX_PRESENT_HZ" == 40 ]]
fi
[[ "$SILVEX_FG60" == "${EXPECT_FG60:-$WINMAC_METALFX_FG}" ]]
[[ -z "${WINMAC_KEPT_MIPS_MB:-}" && "$SILVEX_TITLE" == 'Silvex by @zidhuxd' ]]
echo "${WINMAC_STREAM_BUDGET:-title} ${SILVEX_PRESENT_HZ:-0}" > "$TEST_REPORT.low"
[[ "$WINMAC_METALFX_FG" == 0 || "$SILVEX_FG60_REAL" == "${EXPECT_REAL:-$SILVEX_FG60_REAL}" ]]
echo "$WINMAC_RENDER_SCALE $WINMAC_GRAPHICS_PRESET $WINMAC_FIDELITYFX_METALFX $WINMAC_METALFX_FG ${WINMAC_METALFX_SHARPNESS:-auto}" > "$TEST_REPORT"
STUB
chmod +x "$WINMAC_ROOT/tools/macos/winmac.sh"
export TEST_REPORT="$tmp/report"
while read -r mode expected; do
  : > "$TEST_REPORT"
  EXPECT_OUTPUT=$([[ "$mode" == 4 ]] && echo 1280x720 || echo 1920x1080) "$launcher" "$mode" "$tmp/Local Folder/Test.exe" > "$tmp/out"
  [[ $(cat "$TEST_REPORT") == "$expected" ]] || { echo "Preset $mode failed" >&2; exit 1; }
done <<'CASES'
1 0.40 ultralow temporal 0 0.40
2 0.50 low temporal 1 0.35
3 0.60 cap temporal 1 0.30
4 0.60 ultralow temporal 0 0.35
5 0.66 cap temporal 1 0.30
CASES
if SILVEX_PRESENT_HZ=40 "$launcher" 1 "$tmp/Local Folder/Test.exe" >/dev/null 2>&1; then exit 1; fi
printf ' SILVEX_PRESENT_HZ' >> "$bridge"
touch "$WINMAC_ROOT/.silvex-timing"
EXPECT_OUTPUT=1280x720 "$launcher" 4 "$tmp/Local Folder/Test.exe" >/dev/null
[[ $(cat "$TEST_REPORT.low") == '2800 30' ]]
"$launcher" 1 "$tmp/Local Folder/Test.exe" >/dev/null
[[ $(cat "$TEST_REPORT.low") == 'title 40' ]]
rm "$WINMAC_ROOT/.silvex-timing"
while read -r id expected; do
  EXPECT_OUTPUT=1280x720 SILVEX_SAVED_ID=1 "$launcher" "$id" "$tmp/Local Folder/Test.exe" >/dev/null
  [[ $(cat "$TEST_REPORT") == "$expected" ]] || { echo "Saved preset $id failed" >&2; exit 1; }
done <<'SAVED'
1 0.60 ultralow spatial 0 auto
4 0.80 ultralow temporal 1 0.35
5 1.00 low temporal 1 0.25
SAVED
EXPECT_OUTPUT=1280x720 TEST_SPEED=1 SILVEX_SAVED_ID=1 SILVEX_SCALE=70 SILVEX_SHARP=40 SILVEX_FG=0 SILVEX_LIGHT_WORLD=1 SILVEX_PRESENT_HZ=40 "$launcher" 3 "$tmp/Local Folder/Test.exe" >/dev/null
[[ $(cat "$TEST_REPORT") == "0.70 ultralow temporal 0 0.40" ]]
if SILVEX_PRESENT_HZ=99 "$launcher" 2 "$tmp/Local Folder/Test.exe" >/dev/null 2>&1; then exit 1; fi
if "$launcher" 7 "$tmp/Local Folder/Test.exe" >/dev/null 2>&1; then exit 1; fi
while read -r mode held; do
  EXPECT_OUTPUT="$mode" SILVEX_OUTPUT="$mode" SILVEX_SCALE=75 SILVEX_SHARP=8 SILVEX_FG=0 "$launcher" 5 "$tmp/Local Folder/Test.exe" >/dev/null
  [[ $(cat "$TEST_REPORT") == "$held cap temporal 0 0.08" ]]
done <<'SIZES'
1280x720 0.75
1664x936 0.75
1920x1080 0.66
SIZES
SILVEX_DETAIL=1 "$launcher" 2 "$tmp/Local Folder/Test.exe" >/dev/null
[[ $(cat "$TEST_REPORT") == "0.50 cap temporal 1 0.35" ]]
for ms in 5 09 201 1000 x; do
  if SILVEX_AUDIO_CUSHION_MS=$ms "$launcher" 5 "$tmp/Local Folder/Test.exe" >/dev/null 2>&1; then exit 1; fi
done
EXPECT_AUDIO=000 WINMAC_AUDIO_PRIORITY=0 WINMAC_APU_ASYNC=0 WINMAC_DSP_ASYNC=0 "$launcher" 5 "$tmp/Local Folder/Test.exe" >/dev/null
EXPECT_FG60=0 SILVEX_FG60=0 "$launcher" 5 "$tmp/Local Folder/Test.exe" >/dev/null
EXPECT_REAL=30 SILVEX_FG60_REAL=30 "$launcher" 5 "$tmp/Local Folder/Test.exe" >/dev/null
for rate in 14 61 x; do
  if SILVEX_FG60_REAL=$rate "$launcher" 5 "$tmp/Local Folder/Test.exe" >/dev/null 2>&1; then exit 1; fi
done
EXPECT_CUSHION=0 SILVEX_AUDIO_CUSHION_MS=0 "$launcher" 5 "$tmp/Local Folder/Test.exe" >/dev/null
if SILVEX_SCALE=101 "$launcher" 5 "$tmp/Local Folder/Test.exe" >/dev/null 2>&1; then exit 1; fi
if SILVEX_OUTPUT=4k "$launcher" 5 "$tmp/Local Folder/Test.exe" >/dev/null 2>&1; then exit 1; fi
if "$launcher" 6 "$tmp/Local Folder/Test.exe" >/dev/null 2>&1; then exit 1; fi
if "$launcher" 3 "$WINMAC_ROOT/target/wine-cx/bin/wine" >/dev/null 2>&1; then exit 1; fi
touch "$WINMAC_ROOT/inside.exe"
if "$launcher" 3 "$WINMAC_ROOT/inside.exe" >/dev/null 2>&1; then exit 1; fi
echo 'PASS   Patch, every patched file, the way back, keyboard guide, five profiles, pacing, light traffic and input validation. No game required.'

# The 1.3 engine: its own presets, frame rates, 2x to 4x, one player, saves from the engine before it.
new="$tmp/Engines/WinMac-1.3"
mkdir -p "$new/tools/macos" "$new/target/release" "$new/target/metal/arm64-unix" "$new/target/metal/x86_64-unix" "$new/target/metal/x86_64-windows" "$new/target/wine-cx/bin" "$new/target/wine-cx/lib/external/D3DMetal.framework" "$new/target/x86_64-pc-windows-gnullvm/release" "$tmp/Engines/WinMac-1.2/target/wineprefix-play" "$tmp/support"
touch "$new/.winmac-root" "$new/.silvex-next" "$new/.silvex-prebuilt" "$new/target/metal/arm64-unix/winmac_metal.dylib" "$new/target/metal/x86_64-windows/winmac_metal.dll" "$new/target/x86_64-pc-windows-gnullvm/release/winmac.exe"
printf '#!/bin/sh\nexit 99\n' | tee "$new/target/wine-cx/bin/wine" > "$new/target/release/winmac"
cat > "$new/tools/macos/saves-folder.sh" <<'STUB'
#!/bin/sh
echo "$WINEPREFIX" > "$TEST_REPORT.saves"
mkdir -p "$WINMAC_SUPPORT_DIR/Saves"
echo "$WINMAC_SUPPORT_DIR/Saves"
STUB
cat > "$new/tools/macos/repro-native.sh" <<'STUB'
#!/bin/bash
set -eu
if [[ "${WINMAC_PREWARM:-}" == recent ]]; then echo ready > "$TEST_REPORT.recent"; exit 1; fi
if [[ "${WINMAC_PREWARM:-}" == pipelines ]]; then echo "$WINMAC_OUTPUT window $WINMAC_PREWARM_WINDOW" > "$TEST_REPORT.all"; exit 0; fi
[[ "$#" == 1 && "$1" == */Test.exe && "$WINMAC_ONE_PAD$WINMAC_APP" == 11 && "$WINMAC_APP_NAME" == 'Silvex Game' && "$SILVEX_TITLE" == 'Silvex by @zidhuxd' ]]
[[ "$RAYS$WINMAC_GPU$WINMAC_SET$WINMAC_CONSOLE" == 0metal16gbseries-s && -z "$WINMAC_KEYS" && "$WINMAC_AUDIO_CUSHION_MS" == 60 ]]
echo "$WINMAC_OUTPUT ${WINMAC_UPSCALER_MODE:-${WINMAC_RENDER_SCALE}} $WINMAC_METALFX_FG $WINMAC_FG_MULTIPLIER $WINMAC_DRAW_SCALE ${WINMAC_FRAME_RATE:-none}${WINMAC_FRAME_RATE_START:+ start $WINMAC_FRAME_RATE_START}" > "$TEST_REPORT"
[[ "$WINMAC_METALFX_TEMPORAL_CLAMP" == 1 ]]
echo "${WINMAC_METAL_DRAWABLE:-panel}" > "$TEST_REPORT.screen"
echo "${WINMAC_WATER_WAVES:-0} ${WINMAC_WATER_TESSELLATION:-0} $WINMAC_DRAW_SCALE $WINMAC_TRAFFIC_DENSITY $WINMAC_CROWD_DENSITY" > "$TEST_REPORT.world"
echo "${WINMAC_TEXTURE_BACK:-none}" > "$TEST_REPORT.water"
echo "$WINMAC_PATH_TABLE$WINMAC_MIXER_FILTER$WINMAC_MTL4_CLAMP_BARRIER $WINMAC_THREAD_ORDER" > "$TEST_REPORT.speed"
echo "$WINMAC_METALFX_FG_SETTLE$WINMAC_METALFX_FG_PROJECT${WINMAC_METALFX_FG_FLOW_DIV:--} ${WINMAC_METALFX_CALM:-0}${WINMAC_METALFX_CALM_EDGES:-0}${WINMAC_METALFX_RIM:-0} ${WINMAC_AMBIENT_NOISE_MOVES:-0}${WINMAC_METAL_AMBIENT_SMOOTH:-0}${WINMAC_METALFX_SOFT_LIGHT:-0} ${WINMAC_GLASS_SMOOTH:-1} $WINMAC_DEPTH_OF_FIELD$WINMAC_VIGNETTE$WINMAC_DARK_EDGES$WINMAC_HEAT_HAZE ${WINMAC_TREE_QUALITY:-0}${WINMAC_LIGHTING_QUALITY:-0} $WINMAC_MTL4_PRESENT_WHEN_DONE" > "$TEST_REPORT.look"
STUB
chmod +x "$new"/tools/macos/*.sh "$new/target/wine-cx/bin/wine" "$new/target/release/winmac"
next() { WINMAC_SUPPORT_DIR="$tmp/support" WINMAC_ROOT="$new" SILVEX_SAVED_ID=1 "$launcher" "$@"; }
if WINMAC_ROOT="$new" "$launcher" --check-runtime >/dev/null 2>&1; then echo 'Bridge without frame samples accepted' >&2; exit 1; fi
printf 'SILVEX_SHADER_STATUS' > "$new/target/metal/x86_64-unix/winmac_metal.so"
WINMAC_ROOT="$new" "$launcher" --check-runtime >/dev/null
WINMAC_ROOT="$new" "$launcher" --check >/dev/null
while read -r id rate fg times expected; do
  SILVEX_PRESENT_HZ=$rate SILVEX_FG=$fg SILVEX_FG_MULTIPLIER=$times next "$id" "$tmp/Local Folder/Test.exe" >/dev/null
  [[ $(cat "$TEST_REPORT") == "$expected" ]] || { echo "New engine preset $id failed: $(cat "$TEST_REPORT")" >&2; exit 1; }
done <<'NEW'
6 40 0 2 1920x1080 0.40 0 2 0.50 40
6 40 1 3 1920x1080 45% 1 3 0.50 40
7 24 1 2 1920x1080 45% 1 2 0.50 24 start 30
7 20 1 4 1920x1080 45% 1 4 0.50 20 start 30
8 30 1 3 1920x1080 60% 1 3 0.70 30
9 60 1 2 1920x1080 66% 1 2 1.00 60
4 30 1 2 1280x720 0.80 1 2 0.70 30
5 30 1 2 1280x720 1.00 1 2 0.70 30
10 0 0 2 1280x720 60% 0 2 0.40 30
10 40 0 2 1280x720 60% 0 2 0.40 40
NEW
[[ $(cat "$TEST_REPORT.saves") == "$tmp/Engines/WinMac-1.2/target/wineprefix-play" && $(cat "$TEST_REPORT.recent") == ready && ! -e "$tmp/support/Saves/controls.ini" ]]
for bad in SILVEX_SCREEN_SCALE=2 SILVEX_PRESENT_HZ=35 SILVEX_FG=2 SILVEX_SCALE=101 SILVEX_OUTPUT=4k; do
  if env "$bad" WINMAC_SUPPORT_DIR="$tmp/support" WINMAC_ROOT="$new" SILVEX_SAVED_ID=1 "$launcher" 7 "$tmp/Local Folder/Test.exe" >/dev/null 2>&1; then echo "$bad accepted" >&2; exit 1; fi
done
[[ $(cat "$TEST_REPORT.screen") == panel ]]
SILVEX_SCREEN_SCALE=0 next 7 "$tmp/Local Folder/Test.exe" >/dev/null
[[ $(cat "$TEST_REPORT.screen") == game ]]
# Water and world: the preset's own, then the player's.
while read -r id set expected; do
  env ${set//,/ } WINMAC_SUPPORT_DIR="$tmp/support" WINMAC_ROOT="$new" SILVEX_SAVED_ID=1 "$launcher" "$id" "$tmp/Local Folder/Test.exe" >/dev/null
  [[ $(cat "$TEST_REPORT.world") == "$expected" ]] || { echo "World settings $id $set failed: $(cat "$TEST_REPORT.world")" >&2; exit 1; }
done <<'WORLD'
7 A=1 0 0 0.50 0.35 0.35
8 A=1 0 0 0.70 0.50 0.50
9 A=1 0 0 1.00 0.50 0.50
9 SILVEX_WATER=1 2 1 1.00 0.50 0.50
7 SILVEX_WATER=2,SILVEX_DRAW=120,SILVEX_TRAFFIC=0,SILVEX_CROWD=5 3 2 1.20 0.00 0.05
7 SILVEX_LIGHT_WORLD=1,SILVEX_CROWD=100 0 0 0.40 0.20 1.00
WORLD
for bad in SILVEX_WATER=3 SILVEX_DRAW=10 SILVEX_DRAW=151 SILVEX_TRAFFIC=x SILVEX_CROWD=-1 SILVEX_CROWD=050; do
  if env "$bad" WINMAC_SUPPORT_DIR="$tmp/support" WINMAC_ROOT="$new" SILVEX_SAVED_ID=1 "$launcher" 7 "$tmp/Local Folder/Test.exe" >/dev/null 2>&1; then echo "$bad accepted" >&2; exit 1; fi
done
# How frames are made, the picture fixes, the screen effects and the richer levels.
while read -r set expected; do
  env ${set//,/ } WINMAC_SUPPORT_DIR="$tmp/support" WINMAC_ROOT="$new" SILVEX_SAVED_ID=1 "$launcher" 7 "$tmp/Local Folder/Test.exe" >/dev/null
  [[ $(cat "$TEST_REPORT.look") == "$expected" ]] || { echo "Picture settings $set failed: $(cat "$TEST_REPORT.look")" >&2; exit 1; }
done <<'LOOK'
A=1 112 000 000 1 1111 00 1
SILVEX_STEADY_EDGES=1,SILVEX_SMOOTH_LIGHT=1,SILVEX_SMOOTH_GLASS=1 112 0.811 111 5 1111 00 1
SILVEX_FG_METHOD=fast,SILVEX_STEADY_EDGES=1 114 0.811 000 1 1111 00 1
SILVEX_FG_METHOD=motion,SILVEX_SMOOTH_LIGHT=1 01- 000 111 1 1111 00 1
SILVEX_FG_METHOD=metalfx,SILVEX_SMOOTH_GLASS=1 00- 000 000 5 1111 00 1
SILVEX_SCREEN_BLUR=0,SILVEX_DARK_CORNERS=0,SILVEX_HEAT_HAZE=0,SILVEX_PLANTS=1,SILVEX_LIGHTING=1 112 000 000 1 0000 12 1
LOOK
for bad in SILVEX_FG_METHOD=x SILVEX_STEADY_EDGES=2 SILVEX_HEAT_HAZE=on SILVEX_PLANTS=2 SILVEX_LIGHTING=9; do
  if env "$bad" WINMAC_SUPPORT_DIR="$tmp/support" WINMAC_ROOT="$new" SILVEX_SAVED_ID=1 "$launcher" 7 "$tmp/Local Folder/Test.exe" >/dev/null 2>&1; then echo "$bad accepted" >&2; exit 1; fi
done
# The engine's shortcuts and the order of the game's threads. Without a choice, the order goes by the Mac's fast cores.
cores=$(/usr/sbin/sysctl -n hw.perflevel0.physicalcpu 2>/dev/null || echo 8)
while read -r set expected; do
  env ${set//,/ } WINMAC_SUPPORT_DIR="$tmp/support" WINMAC_ROOT="$new" SILVEX_SAVED_ID=1 "$launcher" 7 "$tmp/Local Folder/Test.exe" >/dev/null
  [[ $(cat "$TEST_REPORT.speed") == "$expected" ]] || { echo "Speed settings $set failed: $(cat "$TEST_REPORT.speed")" >&2; exit 1; }
done <<SPEED
A=1 111 $(( cores <= 4 ))
SILVEX_SHORTCUTS=0,SILVEX_THREAD_ORDER=1 000 1
SILVEX_THREAD_ORDER=0,WINMAC_MIXER_FILTER=0 101 0
SPEED
for bad in SILVEX_SHORTCUTS=2 SILVEX_THREAD_ORDER=x; do
  if env "$bad" WINMAC_SUPPORT_DIR="$tmp/support" WINMAC_ROOT="$new" SILVEX_SAVED_ID=1 "$launcher" 7 "$tmp/Local Folder/Test.exe" >/dev/null 2>&1; then echo "$bad accepted" >&2; exit 1; fi
done
# Every shader ahead of play, without the game.
rm -f "$TEST_REPORT" "$TEST_REPORT.recent"
SILVEX_PREPARE=all next 7 "$tmp/Local Folder/Test.exe" >/dev/null
[[ $(cat "$TEST_REPORT.all") == '1920x1080 window 0' && ! -e "$TEST_REPORT" && ! -e "$TEST_REPORT.recent" ]]
next 7 "$tmp/Local Folder/Test.exe" >/dev/null
[[ $(tr ',' '\n' < "$TEST_REPORT.water" | wc -l) -eq 9 ]]
printf 1.3-1 > "$new/.silvex-prebuilt"
next 7 "$tmp/Local Folder/Test.exe" >/dev/null
[[ $(cat "$TEST_REPORT.water") == none ]]
: > "$new/.silvex-prebuilt"
if SILVEX_FG=1 SILVEX_FG_MULTIPLIER=5 next 7 "$tmp/Local Folder/Test.exe" >/dev/null 2>&1; then exit 1; fi
echo 'walk = G' > "$tmp/support/Saves/controls.ini"
SILVEX_BUTTONS=BAXYLR next 7 "$tmp/Local Folder/Test.exe" >/dev/null
SILVEX_BUTTONS=BAXYLR next 7 "$tmp/Local Folder/Test.exe" >/dev/null
[[ $(grep -c '^pad_b = A$' "$tmp/support/Saves/controls.ini") == 1 && $(grep -c '^pad_a = B$' "$tmp/support/Saves/controls.ini") == 1 ]]
SILVEX_BUTTONS=ABXYLR next 7 "$tmp/Local Folder/Test.exe" >/dev/null
[[ $(cat "$tmp/support/Saves/controls.ini") == 'walk = G' ]]
echo 'PASS   New engine: presets, frame rates, 2x to 4x frame generation, saves, water, world, picture fixes, speed, shaders ahead of play and pad buttons.'

# Use the exact pin over a local file transport, an isolated HOME and no Wine.
# --prepare fetches and verifies sources without installing dependencies.
export HOME="$tmp/installer-home"
export GIT_CONFIG_COUNT=1
export GIT_CONFIG_KEY_0="url.file://$(cd "$source_dir" && pwd -P).insteadOf"
export GIT_CONFIG_VALUE_0="https://github.com/Dhwaj1108/WinMac-16GB.git"
install="$here/install.zsh"
managed="$HOME/Library/Application Support/Silvex/Engines/WinMac-1.2"
"$install" --prepare
"$install" --prepare
test -f "$managed/.silvex-managed"
test ! -f "$managed/.silvex-ready"
WINMAC_ROOT="$managed" "$launcher" --check >/dev/null
# An edited engine is never overwritten.
echo >> "$managed/crates/winmac-hle/src/modules/apu.rs"
if "$install" --prepare >/dev/null 2>&1; then echo 'An edited engine was accepted' >&2; exit 1; fi
sed -i '' '$d' "$managed/crates/winmac-hle/src/modules/apu.rs"
"$install" --prepare >/dev/null
# Engines from the published releases are updated in place, whichever patch they stopped at.
if git -C "$here" rev-parse -q --verify 'v1.0.1^{commit}' >/dev/null 2>&1; then
  mkdir "$tmp/published"
  for p in "${order[@]}"; do git -C "$here" show "v1.0.1:$p.patch" > "$tmp/published/$p.patch"; done
  mkdir -p "$managed/target/wineprefix-play"
  echo saved > "$managed/target/wineprefix-play/original"
  for last in shader-progress studio metal-cache performance audio smooth; do
    for p in smooth audio performance metal-cache studio shader-progress wasd; do git -C "$managed" apply --reverse --whitespace=nowarn "$here/$p.patch"; done
    for p in "${order[@]}"; do git -C "$managed" apply --whitespace=nowarn "$tmp/published/$p.patch"; [[ "$p" != "$last" ]] || break; done
    if [[ "$last" == studio ]]; then
      if WINMAC_ROOT="$managed" "$launcher" --check >/dev/null 2>&1; then echo '2.0.0 Metal bridge accepted without update' >&2; exit 1; fi
    else WINMAC_ROOT="$managed" "$launcher" --check >/dev/null; fi
    "$install" --prepare | grep 'Updating the engine source' >/dev/null
    WINMAC_ROOT="$managed" "$launcher" --check | grep '^Patch and profiles checked' >/dev/null
  done
  test "$(cat "$managed/target/wineprefix-play/original")" = saved
  echo 'PASS   Engines from published releases update in place, and saves stay.'
fi
mkdir -p "$managed/target/metal/x86_64-unix" "$managed/target/metal/x86_64-windows" "$managed/target/wine-cx/bin" "$managed/target/x86_64-pc-windows-gnullvm/release"
cp "$WINMAC_ROOT/target/wine-cx/bin/wine" "$managed/target/wine-cx/bin/wine"
touch "$managed/target/metal/x86_64-unix/winmac_metal.so" "$managed/target/metal/x86_64-windows/winmac_metal.dll" "$managed/target/x86_64-pc-windows-gnullvm/release/winmac.exe"
if WINMAC_ROOT="$managed" "$launcher" --check-runtime >/dev/null 2>&1; then
  echo "Outdated compiled bridge accepted" >&2
  exit 1
fi
printf 'SILVEX_BINARY_ARCHIVE silvex.samples' > "$managed/target/metal/x86_64-unix/winmac_metal.so"
cp -R "$WINMAC_ROOT/target/wine-cx/lib" "$managed/target/wine-cx/"
WINMAC_ROOT="$managed" "$launcher" --check-runtime >/dev/null
echo "PASS   An edited engine is left alone, and an old compiled bridge is detected."
printf '\n# edited locally\n' >> "$managed/setup.sh"
if "$install" --prepare >/dev/null 2>&1; then
  echo 'Local setup changes were accepted' >&2
  exit 1
fi
grep -q 'edited locally' "$managed/setup.sh"
for p in smooth audio performance metal-cache studio shader-progress wasd; do git -C "$WINMAC_ROOT" apply --reverse --whitespace=nowarn "$here/$p.patch"; done
git -C "$WINMAC_ROOT" apply "$here/wasd-v1.1.patch"
"$launcher" --check-runtime
if SILVEX_FULLSCREEN=1 "$launcher" --check-runtime >/dev/null 2>&1; then
  echo 'Fullscreen enabled on an old patch' >&2
  exit 1
fi
echo 'PASS   Fresh setup, retry, source change detection and legacy fallback.'

#!/bin/zsh -f
# SPDX-License-Identifier: GPL-3.0-or-later
# Portable launcher for a separately installed, patched WinMac checkout.
set -eu
setopt pipefail
umask 077
here=${0:A:h}
engine=${WINMAC_ROOT:-"$here/../WinMac-16GB"}
engine=${engine:A}
base=c5e5aa9f6ff596ead3bf9637c83151fe4a88ffa1
export PATH="/opt/homebrew/opt/rustup/bin:/opt/homebrew/bin:$PATH"

fail() { print -ru2 -- "$*"; exit 1; }

controls() {
  cat <<'KEYS'

  CAR / BOAT     F enter or exit   W gas   S brake / reverse   A D steer
                 E horn            Q RB    Space X
  ON FOOT        WASD move         Shift sprint   Space jump   V camera
  PROMPTS        Return = A        B X Y match   U = LT   O = RT
  CAMERA         Trackpad or I J K L          Fn + F8 releases the pointer
  SETTINGS       Fn + F10          Esc pause     Fn + F11 fullscreen (v1.2)

  BOAT           H enables DRIVE   G toggles DRIVE / WALK (H needs v1.2)
  DRIVE appears at the top in vehicle mode. Release W before you press F.
  If the mode is wrong, release W and S, then tap G to switch controls only.
  Y sends the controller button without changing modes.

  Gaadi mein baithne ke liye F dabao, phir W pakdo.
  Agar paidal ho aur DRIVE dikh raha hai, G dabao.

KEYS
}

preset() {
  local choice=$1 scale quality=ultralow fx=spatial fg=0 draw=0.40 skip=1 hd=0
  unset WINMAC_METALFX_SHARPNESS
  case "$choice" in
    1) scale=0.60 ;;
    2) scale=0.40 ;;
    3) scale=0.60; fx=temporal; fg=1 ;;
    4) scale=0.80; fx=temporal; fg=1; export WINMAC_METALFX_SHARPNESS=0.35 ;;
    5) scale=1.00; fx=temporal; fg=1; quality=low; draw=0.50; skip=0
       export WINMAC_METALFX_SHARPNESS=0.25 ;;
    # 1080p output. 1 to 5 are the 720p presets of earlier versions.
    6) scale=0.40; fx=temporal; fg=0; draw=0.33; hd=1; export WINMAC_METALFX_SHARPNESS=0.40
       export SILVEX_LIGHT_WORLD="${SILVEX_LIGHT_WORLD:-1}" ;;
    7) scale=0.50; fx=temporal; fg=1; hd=1; quality=low; draw=0.50; export WINMAC_METALFX_SHARPNESS=0.35 ;;
    8) scale=0.60; fx=temporal; fg=1; hd=1; quality=cap; draw=0.70; skip=0; export WINMAC_METALFX_SHARPNESS=0.30 ;;
    9) scale=0.75; fx=temporal; fg=1; hd=1; quality=cap; draw=0.70; skip=0; export WINMAC_METALFX_SHARPNESS=0.30 ;;
    *) fail 'Choose a preset from 1 to 9.' ;;
  esac
  local output=1280x720
  (( ! hd )) || output=1920x1080
  case "${SILVEX_OUTPUT:-$output}" in
    1280x720|1664x936|1920x1080) output="${SILVEX_OUTPUT:-$output}" ;;
    *) fail 'Unsupported display size.' ;;
  esac
  if [[ -n "${SILVEX_SCALE:-}" ]]; then
    [[ "$SILVEX_SCALE" == [4-9][0-9] || "$SILVEX_SCALE" == 100 ]] || fail 'Invalid render scale.'
    printf -v scale '%d.%02d' $(( SILVEX_SCALE / 100 )) $(( SILVEX_SCALE % 100 ))
  fi
  if [[ "$fx" == temporal ]]; then
    case "${SILVEX_FG:-$fg}" in 0|1) fg="${SILVEX_FG:-$fg}" ;; *) fail 'Invalid frame generation option.' ;; esac
    if [[ -n "${SILVEX_SHARP:-}" ]]; then
      [[ "$SILVEX_SHARP" == [0-9] || "$SILVEX_SHARP" == [1-9][0-9] || "$SILVEX_SHARP" == 100 ]] || fail 'Invalid sharpness.'
      printf -v WINMAC_METALFX_SHARPNESS '%d.%02d' $(( SILVEX_SHARP / 100 )) $(( SILVEX_SHARP % 100 ))
      export WINMAC_METALFX_SHARPNESS
    fi
  fi
  if [[ "${SILVEX_DETAIL:-0}" == 1 ]]; then
    quality=cap; draw=0.70; skip=0
  fi
  export WINMAC_SET=16gb WINMAC_CONSOLE=series-s WINMAC_GPU=metal RAYS=0
  export WINMAC_KEYMAP=pc WINMAC_HOST_KEYS=1 WINMAC_KEYS='' WINMAC_INPUT_WATCH=0
  export WINMAC_OUTPUT="$output" WINMAC_OUTPUT_SIZE="$output" WINMAC_RENDER_SCALE="$scale"
  export WINMAC_GRAPHICS_PRESET="$quality" WINMAC_SKIP_PROBE_RESOLVE="$skip"
  export WINMAC_DRAW_SCALE="$draw" WINMAC_TRAFFIC_DENSITY=0.25 WINMAC_CROWD_DENSITY=0.20
  case "${SILVEX_LIGHT_WORLD:-0}" in
    0) ;;
    1) export WINMAC_DRAW_SCALE=0.33 WINMAC_TRAFFIC_DENSITY=0.15 WINMAC_CROWD_DENSITY=0.15 ;;
    *) fail 'Invalid world detail setting.' ;;
  esac
  case "${SILVEX_PRESENT_HZ:-0}" in
    0|30|40) ;;
    *) fail 'Invalid pacing target.' ;;
  esac
  if [[ "$fg" == 1 ]]; then export SILVEX_PRESENT_HZ=0; fi
  export WINMAC_FIDELITYFX_METALFX="$fx" WINMAC_METALFX_FG="$fg" WINMAC_METALFX_FG_CLEAN=1
  # Frame generation on its own 60 Hz display thread. A MacBook Air has no fan: at full speed it
  # overheats within minutes, then the game lags and the sound breaks, so the real rate is held to
  # one it can keep. SILVEX_FG60=0 is the earlier frame generation, SILVEX_FG60_REAL=0 no limit.
  if [[ "$fg" == 1 ]]; then
    export SILVEX_FG60="${SILVEX_FG60:-1}"
    if [[ -z "${SILVEX_FG60_REAL:-}" ]]; then
      case "$(/usr/sbin/system_profiler SPHardwareDataType 2>/dev/null)" in
        *'Model Name: MacBook Air'*) SILVEX_FG60_REAL=16 ;;
        *) SILVEX_FG60_REAL=0 ;;
      esac
    fi
    [[ "$SILVEX_FG60" == [01] ]] || fail 'Invalid display thread option.'
    [[ "$SILVEX_FG60_REAL" == 0 || "$SILVEX_FG60_REAL" == 1[5-9] || "$SILVEX_FG60_REAL" == [2-5][0-9] || "$SILVEX_FG60_REAL" == 60 ]] ||
      fail 'Invalid real frame rate.'
    export SILVEX_FG60_REAL
  else
    export SILVEX_FG60=0
  fi
  export WINMAC_METAL_PRESENT_FILTER=linear WINMAC_METAL_RETINA=0 WINMAC_METAL_TEX_MIP_DROP=0
  # Sound kept queued by the patched CoreAudio driver. 0 is Wine's own timing.
  local cushion=${SILVEX_AUDIO_CUSHION_MS:-60}
  [[ "$cushion" == 0 || "$cushion" == [1-9][0-9] || "$cushion" == 1[0-9][0-9] || "$cushion" == 200 ]] || fail 'Invalid audio buffer.'
  export SILVEX_AUDIO_CUSHION_MS="$cushion"
  # The game mixes sound on one thread that needs a block every 5.3 ms. Keep it
  # ahead of streaming threads and decode on others. 0 turns each one off.
  export WINMAC_AUDIO_PRIORITY="${WINMAC_AUDIO_PRIORITY:-1}" WINMAC_APU_ASYNC="${WINMAC_APU_ASYNC:-1}" WINMAC_DSP_ASYNC="${WINMAC_DSP_ASYNC:-1}"
  # The window's picture is drawn at the output's own width, not at the display's points.
  if [[ "$output" == 1920x1080 ]]; then export SILVEX_DRAWABLE_WIDTH=1920; else unset SILVEX_DRAWABLE_WIDTH; fi
  # The borderless window of earlier engines does not count as full screen for macOS. Use its own where the
  # engine has it. Game Mode also needs an app macOS knows as a game, or Xcode's gamepolicyctl (below).
  if [[ "${SILVEX_FULLSCREEN:-0}" == 1 ]] &&
     LC_ALL=C /usr/bin/grep -aqF 'SILVEX_GAME_MODE' "$engine/target/metal/x86_64-unix/winmac_metal.so" 2>/dev/null; then
    export SILVEX_GAME_MODE=1 SILVEX_FULLSCREEN=0
  fi
  export WINMAC_METAL_GOVERNOR=1 WINMAC_METAL_FPS_OVERLAY="${WINMAC_METAL_FPS_OVERLAY:-1}"
  print -r -- "$choice  output=$output  scale=$scale  $quality  $fx  FG=$fg  sharpness=${WINMAC_METALFX_SHARPNESS:-auto}"
}

# Keep saved app IDs stable. Interactive numbers always match the current cards.
public_choice() {
  case "$choice" in
    1) if [[ -f "$engine/.silvex-timing" ]]; then export SILVEX_PRESENT_HZ="${SILVEX_PRESENT_HZ:-40}"; fi
       choice=6 ;;
    2) choice=7 ;;
    3) choice=8 ;;
    4) choice=9 ;;
    *) fail 'Choose a preset from 1 to 4.' ;;
  esac
}

# The 2.0 patch touches the same lines as WASD. Rebuild its expected
# files in a private index without changing the user's checkout.
check_studio() (
  set -e
  cd "$engine" || exit 1
  local tmp
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/silvex-check.XXXXXXXX") || exit 1
  trap '/bin/rm -rf -- "$tmp"' EXIT
  export GIT_INDEX_FILE="$tmp/index"
  git read-tree "$base" &&
    git apply --cached "$here/wasd.patch" "$here/shader-progress.patch" &&
    git apply --cached "$here/studio.patch" &&
    git apply --cached "$here/metal-cache.patch" || exit 1
  # smooth.patch changes lines around the frame timing patch, so it is looked for first.
  if git apply --reverse --check "$here/smooth.patch" 2>/dev/null; then
    git apply --cached "$here/performance.patch" &&
      git apply --cached --include=tools/macos/metal-bridge.sh "$here/smooth.patch" || exit 1
  elif git apply --reverse --check "$here/performance.patch" 2>/dev/null; then
    git apply --cached "$here/performance.patch" || exit 1
  fi
    git diff --quiet -- crates/winmac-hle/src/modules/gameinput.rs crates/winmac-hle/src/modules/lifecycle.rs crates/winmac-gpu/src/overlay.rs crates/winmac-game/src/hooks.rs tools/macos/metal-bridge.sh
)

check_source() {
  [[ -f "$engine/.winmac-root" && -x "$engine/tools/macos/repro-native.sh" ]] ||
    fail 'Missing WinMac-16GB. Follow the README or set WINMAC_ROOT to its directory.'
  # The ready-built engine is checked as one archive when it is installed, and needs no Git.
  [[ ! -f "$engine/.silvex-prebuilt" ]] || return 0
  [[ $(git -C "$engine" rev-parse HEAD) == "$base" ]] ||
    fail 'This launcher expects the WinMac commit in the README. Use a separate checkout.'
  if git -C "$engine" apply --reverse --check "$here/smooth.patch" 2>/dev/null ||
     git -C "$engine" apply --reverse --check "$here/performance.patch" 2>/dev/null ||
     git -C "$engine" apply --reverse --check "$here/studio.patch" 2>/dev/null; then
    git -C "$engine" apply --reverse --check "$here/metal-cache.patch" 2>/dev/null ||
      fail 'Update WinMac in Setup before playing. For manual installs, apply metal-cache.patch and rebuild the Metal bridge.'
    check_studio || fail 'The Silvex patches do not match. Check your WinMac source.'
  elif ! git -C "$engine" apply --reverse --check "$here/wasd.patch" 2>/dev/null; then
    git -C "$engine" apply --reverse --check "$here/wasd-v1.1.patch" 2>/dev/null ||
      fail 'The WASD patch is missing or differs from this release. See README.'
    [[ "${SILVEX_FULLSCREEN:-0}" != 1 ]] ||
      fail 'Use Setup to install WinMac 1.2 with fullscreen, or disable Fullscreen.'
    print 'Legacy patch detected. Use G to toggle DRIVE. H and F11 require setup 1.2.'
  fi
}

check_runtime() {
  [[ -x "$engine/target/wine-cx/bin/wine" && -f "$engine/target/metal/x86_64-windows/winmac_metal.dll" &&
     -f "$engine/target/metal/x86_64-unix/winmac_metal.so" &&
     -f "$engine/target/x86_64-pc-windows-gnullvm/release/winmac.exe" ]] ||
    fail 'Complete upstream setup.sh before launching.'
  if [[ "${SILVEX_PRESENT_HZ:-0}" != 0 || -e "$engine/.silvex-timing" ]]; then
    LC_ALL=C /usr/bin/grep -aqF 'SILVEX_PRESENT_HZ' "$engine/target/metal/x86_64-unix/winmac_metal.so" ||
      fail 'Update WinMac in Setup or disable frame pacing.'
  fi
  if [[ -f "$engine/.silvex-prebuilt" ]] || git -C "$engine" apply --reverse --check "$here/metal-cache.patch" 2>/dev/null; then
    LC_ALL=C /usr/bin/grep -aqF 'SILVEX_BINARY_ARCHIVE' "$engine/target/metal/x86_64-unix/winmac_metal.so" ||
      fail 'Your Metal bridge is out of date. Rebuild WinMac in Setup or follow the manual upgrade guide.'
  fi
}

case "${1:-}" in
  --check-runtime)
    check_source
    check_runtime
    print 'WinMac runtime and keyboard patch checked.'
    exit 0 ;;
  --controls) controls; exit 0 ;;
  --check)
    check_source
    for n in 1 2 3 4; do (choice=$n; public_choice; preset "$choice"); done
    print 'Patch and profiles checked. No game opened.'
    exit 0 ;;
  --help|-h)
    print -r -- 'Usage: ./Play\ Silvex.command [--preview | --check | --check-runtime | --controls | 1..4 [local-game.exe]]'
    exit 0 ;;
esac

menu="$here/menu.py"
if [[ "${1:-}" == "--preview" ]]; then
  exec /usr/bin/python3 -I -B "$menu" --preview
fi
if [[ $# == 0 && -t 0 && -t 2 && -z "${NO_COLOR:-}" && "${TERM:-dumb}" != dumb && -f "$menu" && -x /usr/bin/python3 ]]; then
  choice=$(/usr/bin/python3 -I -B "$menu") || exit 1
  [[ -n "$choice" ]] || exit 0
  printf '\033[1;38;5;86m  WINMAC  /  GTA VI   ·   PRESET %s\033[0m\n' "$choice"
  print 'Use only trusted files from a game you own. Wine can access your files.'
else
  print 'WinMac WASD  /  Apple Silicon'
  print 'Purchase your own game. Only use local files you trust and have permission to use.'
  print 'This launcher uses upstream Wine. It does not isolate applications from your files.'
  print '1  Native 40     768 x 432     2  Smooth 1080   960 x 544'
  print '3  Quality 1080 1152 x 656     4  Detail 1080  1440 x 816'
  print '1920 x 1080 output. 2 to 4 request frame generation on supported Macs. K shows controls.'
  choice=${1:-}
  if (( ! $# )); then
    while true; do
      read -r 'choice?Choose 1 to 4, K for controls, or Return to cancel. ' || exit 0
      case "$choice" in
        k|K) controls ;;
        '') exit 0 ;;
        *) break ;;
      esac
    done
  fi
fi
(( $# <= 2 )) || fail 'Too many arguments. Quote paths that contain spaces.'
if [[ "${SILVEX_SAVED_ID:-0}" != 1 ]]; then public_choice; fi
preset "$choice"
check_source
check_runtime
exe=${2:-}
if [[ -z "$exe" ]]; then
  exe=$(/usr/bin/osascript <<'PICK'
try
  set selectedFile to choose file with prompt "Choose the executable from your own compatible game folder"
  return POSIX path of selectedFile
on error number -128
  return ""
end try
PICK
  )
  [[ -n "$exe" ]] || exit 0
fi
exe=${exe:A}
[[ -f "$exe" && "${exe:e:l}" == exe ]] || fail 'Choose a local .exe file from your own game folder.'
[[ "$exe" != "$here/"* && "$exe" != "$engine/"* ]] ||
  fail 'Your game folder must be outside both repositories.'
export WINMAC_GAME_DIR="Z:$(printf '%s' "${exe:h}" | tr '/' '\\')"
print 'F switches vehicle mode. G corrects the mode. Keep this window open while playing.'
cd "$engine"
# Apple's own switch for Game Mode, part of Xcode. It is put back to automatic when the game ends.
if [[ "${SILVEX_GAME_MODE:-0}" == 1 ]] && /usr/bin/xcode-select -p >/dev/null 2>&1 && policy=$(/usr/bin/xcrun -f gamepolicyctl 2>/dev/null) && [[ -x "$policy" ]] &&
   "$policy" game-mode set on >/dev/null 2>&1; then
  print 'Game Mode on.'
  trap '"$policy" game-mode set auto >/dev/null 2>&1' EXIT
  ./tools/macos/repro-native.sh "$exe" &
  game=$!
  trap 'kill -TERM $game 2>/dev/null' TERM INT HUP
  wait $game
  code=$?
  # A forwarded signal ends the first wait early. Stay until the game is gone.
  while kill -0 $game 2>/dev/null; do wait $game; code=$?; done
  exit $code
fi
exec ./tools/macos/repro-native.sh "$exe"

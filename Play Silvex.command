#!/bin/zsh -f
# SPDX-License-Identifier: GPL-3.0-or-later
# Portable launcher for a separately installed, patched WinMac checkout.
set -eu
setopt pipefail
umask 077
here=${0:A:h}
[[ -f "$here/stack.zsh" ]] || { print -ru2 -- 'stack.zsh is missing. Download Silvex again and keep its files together.'; exit 1 }
source "$here/stack.zsh"
engine=${WINMAC_ROOT:-"$here/../WinMac-16GB"}
engine=${engine:A}
next=0
[[ ! -f "$engine/.silvex-next" ]] || next=1
base=$stack_base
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

controls_next() {
  cat <<'KEYS'

  ON FOOT        WASD move         Shift sprint    Space jump      Ctrl crouch
                 Right click aim   Left click fire Q cover         E interact
                 Tab weapons       B melee         F enter vehicle
  DRIVING        W gas             S brake         A D steer       Space handbrake
                 N horn            Z radio         H headlights    F exit
  PHONE, MENU    Arrows            Return accept   Backspace back  Esc pause
  SETTINGS       Fn + F10          Fn + F6 releases the pointer

KEYS
}

# The game sets a fixed amount of memory aside for the pictures it renders into. Past about 1280 x 720 rendered, or
# 1184 x 672 with Ultra water, they do not fit and the game stops itself while it starts.
# most_scale <output> <water> prints the most percent that fits.
most_scale() {
  case "$1" in
    1920x1080) if (( $2 == 2 )); then print 62; else print 66; fi ;;
    1664x936) if (( $2 == 2 )); then print 71; else print 76; fi ;;
    *) if (( $2 == 2 )); then print 92; else print 100; fi ;;
  esac
}

preset() {
  local most choice=$1 scale quality=ultralow fx=spatial fg=0 draw=0.40 skip=1 hd=0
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
    9) scale=0.66; fx=temporal; fg=1; hd=1; quality=cap; draw=0.70; skip=0; export WINMAC_METALFX_SHARPNESS=0.30 ;;
    # Low Memory: a 720p picture, no generated frames, and the game keeps fewer textures itself.
    10) scale=0.60; fx=temporal; fg=0; draw=0.33; export WINMAC_METALFX_SHARPNESS=0.35
        export SILVEX_LIGHT_WORLD="${SILVEX_LIGHT_WORLD:-1}" WINMAC_STREAM_BUDGET="${WINMAC_STREAM_BUDGET:-2800}"
        if [[ -f "$engine/.silvex-timing" && "${SILVEX_PRESENT_HZ:-0}" == 0 ]]; then export SILVEX_PRESENT_HZ=30; fi ;;
    *) fail 'Choose a preset from 1 to 10.' ;;
  esac
  local output=1280x720
  (( ! hd )) || output=1920x1080
  case "${SILVEX_OUTPUT:-$output}" in
    1280x720|1664x936|1920x1080) output="${SILVEX_OUTPUT:-$output}" ;;
    *) fail 'Unsupported display size.' ;;
  esac
  if [[ -n "${SILVEX_SCALE:-}" ]]; then
    [[ "$SILVEX_SCALE" == [4-9][0-9] || "$SILVEX_SCALE" == 100 ]] || fail 'Invalid render scale.'
    most=$(most_scale "$output" 0); if (( SILVEX_SCALE < most )); then most=$SILVEX_SCALE; fi
    printf -v scale '%d.%02d' $(( most / 100 )) $(( most % 100 ))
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
    # Older engines only pace 30 and 40. Their frame generation takes a rate of its own.
    20|24) if [[ "$fg" == 1 ]]; then export SILVEX_FG60_REAL="${SILVEX_FG60_REAL:-$SILVEX_PRESENT_HZ}"; fi
           export SILVEX_PRESENT_HZ=30 ;;
    60) export SILVEX_PRESENT_HZ=0 ;;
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
  export SILVEX_TITLE='Silvex by @zidhuxd'
  # The borderless window of earlier engines does not count as full screen for macOS. Use its own where the
  # engine has it. Game Mode also needs an app macOS knows as a game, or Xcode's gamepolicyctl (below).
  if [[ "${SILVEX_FULLSCREEN:-0}" == 1 ]] &&
     LC_ALL=C /usr/bin/grep -aqF 'SILVEX_GAME_MODE' "$engine/target/metal/x86_64-unix/winmac_metal.so" 2>/dev/null; then
    export SILVEX_GAME_MODE=1 SILVEX_FULLSCREEN=0
  fi
  # Old texture levels stay at the 320 MB of WinMac's own 16gb set. At 0, this engine reads them again and gets slower.
  export WINMAC_METAL_GOVERNOR=1 WINMAC_METAL_FPS_OVERLAY="${WINMAC_METAL_FPS_OVERLAY:-1}"
  print -r -- "$choice  output=$output  scale=$scale  $quality  $fx  FG=$fg  sharpness=${WINMAC_METALFX_SHARPNESS:-auto}"
}

# The WinMac 1.3 engine draws the game's own Series S picture, so a preset only chooses how many
# pixels are rendered, how far the world is drawn and how many frames are shown.
preset_next() {
  local choice=$1 scale fg=2 draw=0.70 traffic=0.50 crowd=0.50 rate=0 hd=1 water=0 name value
  case "$choice" in
    1|2) scale=50; fg=1; hd=0; draw=0.50 ;;
    3) scale=60; hd=0; draw=0.50 ;;
    4) scale=80; hd=0 ;;
    5) scale=100; hd=0 ;;
    6) scale=40; fg=1; draw=0.50; traffic=0.25; crowd=0.25 ;;
    7) scale=45; draw=0.50; traffic=0.35; crowd=0.35 ;;
    8) scale=60 ;;
    9) scale=66; draw=1.00 ;;
    10) scale=60; fg=1; hd=0; draw=0.40; traffic=0.20; crowd=0.20
        export WINMAC_STREAM_BUDGET="${WINMAC_STREAM_BUDGET:-2800}" ;;
    *) fail 'Choose a preset from 1 to 10.' ;;
  esac
  local output=1920x1080
  (( hd )) || output=1280x720
  case "${SILVEX_OUTPUT:-$output}" in
    1280x720|1664x936|1920x1080) output="${SILVEX_OUTPUT:-$output}" ;;
    *) fail 'Unsupported display size.' ;;
  esac
  if [[ -n "${SILVEX_SCALE:-}" ]]; then
    [[ "$SILVEX_SCALE" == [4-9][0-9] || "$SILVEX_SCALE" == 100 ]] || fail 'Invalid render scale.'
    scale=$SILVEX_SCALE
  fi
  case "${SILVEX_FG:-}" in
    '') ;;
    0) fg=1 ;;
    1) if (( fg == 1 )); then fg=2; fi
       case "${SILVEX_FG_MULTIPLIER:-$fg}" in 2|3|4) fg=${SILVEX_FG_MULTIPLIER:-$fg} ;; *) fail 'Invalid frame generation multiple.' ;; esac ;;
    *) fail 'Invalid frame generation option.' ;;
  esac
  # 3x and 4x need a picture rendered at 43 % of the output or more.
  if (( fg > 2 && scale < 44 )); then scale=45; fi
  if [[ "${SILVEX_DETAIL:-0}" == 1 ]]; then draw=1.00; traffic=0.50; crowd=0.50; fi
  case "${SILVEX_LIGHT_WORLD:-0}" in
    0) ;;
    1) draw=0.40; traffic=0.20; crowd=0.20 ;;
    *) fail 'Invalid world detail setting.' ;;
  esac
  # The player's own numbers, in percent of what the game itself would do. They win over everything above.
  for name in DRAW TRAFFIC CROWD; do
    value=SILVEX_$name; value=${(P)value:-}
    [[ -n "$value" ]] || continue
    [[ "$value" == [0-9] || "$value" == [1-9][0-9] || "$value" == 1[0-4][0-9] || "$value" == 150 ]] || fail 'Invalid world detail setting.'
    [[ "$name" != DRAW ]] || (( value >= 20 )) || fail 'Invalid world detail setting.'
    printf -v value '%d.%02d' $(( value / 100 )) $(( value % 100 ))
    case "$name" in DRAW) draw=$value ;; TRAFFIC) traffic=$value ;; CROWD) crowd=$value ;; esac
  done
  # Water. 0 is the picture the game has on Series S. 1 and 2 raise the game's own wave and surface levels.
  case "${SILVEX_WATER:-$water}" in
    0) unset WINMAC_WATER_WAVES WINMAC_WATER_TESSELLATION ;;
    1) export WINMAC_WATER_WAVES=2 WINMAC_WATER_TESSELLATION=1 ;;
    2) export WINMAC_WATER_WAVES=3 WINMAC_WATER_TESSELLATION=2 ;;
    *) fail 'Invalid water setting.' ;;
  esac
  water=${SILVEX_WATER:-$water}
  local most=$(most_scale "$output" $water); if (( scale > most )); then scale=$most; fi
  # The game reads the water the GPU made: heights, currents and calm areas. Without the last five kinds,
  # rivers and pools push swimmers, cars and boats to one side. The first 1.3 engine cannot copy them.
  [[ -f "$engine/.silvex-prebuilt" && "$(<"$engine/.silvex-prebuilt")" == 1.3-1 ]] ||
    export WINMAC_TEXTURE_BACK="${WINMAC_TEXTURE_BACK:-256x256f41,256x256f16,64x64f16,128x128f36,256x256f61,64x64f50,2048x128f62,4096x64f62,4096x64f57}"
  # How the frame between two rendered ones is made. 3x and 4x always follow the game's own motion.
  # flow checks every motion against both frames, fast does it on a smaller picture, motion moves the
  # last frame along and leaves hard spots to MetalFX, metalfx is Apple's own. Before M5 all four are metalfx.
  local method=${SILVEX_FG_METHOD:-flow}
  case "$method" in
    flow) export WINMAC_METALFX_FG_SETTLE=1 WINMAC_METALFX_FG_PROJECT=1 WINMAC_METALFX_FG_FLOW_DIV=2 ;;
    fast) export WINMAC_METALFX_FG_SETTLE=1 WINMAC_METALFX_FG_PROJECT=1 WINMAC_METALFX_FG_FLOW_DIV=4 ;;
    motion) export WINMAC_METALFX_FG_SETTLE=0 WINMAC_METALFX_FG_PROJECT=1 ;;
    metalfx) export WINMAC_METALFX_FG_SETTLE=0 WINMAC_METALFX_FG_PROJECT=0 ;;
    *) fail 'Invalid frame generation method.' ;;
  esac
  # Fixes for the picture. Each works against something a small rendered picture shows, and each costs frames,
  # so they are off unless the player turns them on.
  for name in STEADY_EDGES SMOOTH_LIGHT SMOOTH_GLASS SCREEN_BLUR DARK_CORNERS HEAT_HAZE; do
    value=SILVEX_$name; [[ "${(P)value:-1}" == [01] ]] || fail 'Invalid picture setting.'
  done
  # Railings, wires and window bars that blink, and stepped outlines of what moves.
  if [[ "${SILVEX_STEADY_EDGES:-0}" == 1 ]]; then export WINMAC_METALFX_CALM=0.8 WINMAC_METALFX_CALM_EDGES=1 WINMAC_METALFX_RIM=1
  else unset WINMAC_METALFX_CALM WINMAC_METALFX_CALM_EDGES WINMAC_METALFX_RIM; fi
  # Dots on walls, grain in the shade of cars, frayed sun spots.
  if [[ "${SILVEX_SMOOTH_LIGHT:-0}" == 1 ]]; then export WINMAC_AMBIENT_NOISE_MOVES=1 WINMAC_METAL_AMBIENT_SMOOTH=1 WINMAC_METALFX_SOFT_LIGHT=1
  else unset WINMAC_AMBIENT_NOISE_MOVES WINMAC_METAL_AMBIENT_SMOOTH WINMAC_METALFX_SOFT_LIGHT; fi
  # Blocks in the reflections on car windows.
  if [[ "${SILVEX_SMOOTH_GLASS:-0}" == 1 ]]; then export WINMAC_GLASS_SMOOTH=5; else unset WINMAC_GLASS_SMOOTH; fi
  # The game's own screen effects, on as in the game.
  export WINMAC_DEPTH_OF_FIELD="${SILVEX_SCREEN_BLUR:-1}" WINMAC_HEAT_HAZE="${SILVEX_HEAT_HAZE:-1}"
  export WINMAC_VIGNETTE="${SILVEX_DARK_CORNERS:-1}" WINMAC_DARK_EDGES="${SILVEX_DARK_CORNERS:-1}"
  # The game's own quality levels above Series S.
  case "${SILVEX_PLANTS:-0}" in
    0) unset WINMAC_TREE_QUALITY WINMAC_SEE_THROUGH_SHADOWS WINMAC_GRASS_SHADOWS WINMAC_IMPOSTER_QUALITY ;;
    1) export WINMAC_TREE_QUALITY=1 WINMAC_SEE_THROUGH_SHADOWS=1 WINMAC_GRASS_SHADOWS=1 WINMAC_IMPOSTER_QUALITY=1 ;;
    *) fail 'Invalid detail setting.' ;;
  esac
  case "${SILVEX_LIGHTING:-0}" in
    0) unset WINMAC_LIGHTING_QUALITY WINMAC_TIMECYCLE_QUALITY WINMAC_POM_QUALITY WINMAC_LONG_SHADOWS ;;
    1) export WINMAC_LIGHTING_QUALITY=2 WINMAC_TIMECYCLE_QUALITY=1 WINMAC_POM_QUALITY=2 WINMAC_LONG_SHADOWS=1 ;;
    *) fail 'Invalid detail setting.' ;;
  esac
  # A frame goes to the screen once it is finished. Waiting for it on the GPU could stop the game for 4 seconds.
  export WINMAC_MTL4_PRESENT_WHEN_DONE=1 WINMAC_MTL4_RESET_AFTER_STALL=1
  rate=${SILVEX_PRESENT_HZ:-0}
  case "$rate" in
    0) # A MacBook Air has no fan. Rendering all it can heats it within minutes, and then it slows to
       # half. Half of the frames are generated, so a rate it can hold looks smoother than one it cannot.
       if (( fg > 1 )) && [[ "$(/usr/sbin/sysctl -n hw.model 2>/dev/null)" == *Air* ||
            "$(/usr/sbin/system_profiler SPHardwareDataType 2>/dev/null)" == *'Model Name: MacBook Air'* ]]; then rate=20; fi
       if [[ "$choice" == 10 ]]; then rate=30; fi ;;
    20|24|30|40|60) ;;
    *) fail 'Invalid frame rate.' ;;
  esac
  if [[ -n "${SILVEX_SHARP:-}" ]]; then
    [[ "$SILVEX_SHARP" == [0-9] || "$SILVEX_SHARP" == [1-9][0-9] || "$SILVEX_SHARP" == 100 ]] || fail 'Invalid sharpness.'
    printf -v WINMAC_METALFX_SHARPNESS '%d.%02d' $(( SILVEX_SHARP / 100 )) $(( SILVEX_SHARP % 100 ))
    export WINMAC_METALFX_SHARPNESS
  else
    export WINMAC_METALFX_SHARPNESS=0.35
  fi
  unset WINMAC_UPSCALER_MODE WINMAC_RENDER_SCALE WINMAC_RENDER_SIZE WINMAC_FRAME_RATE
  if (( scale >= 44 && scale <= 66 )); then
    export WINMAC_UPSCALER_MODE="$scale%"
  else
    printf -v WINMAC_RENDER_SCALE '%d.%02d' $(( scale / 100 )) $(( scale % 100 ))
    export WINMAC_RENDER_SCALE
  fi
  export WINMAC_SET=16gb WINMAC_CONSOLE=series-s WINMAC_GPU=metal RAYS=0 WINMAC_KEYMAP=pc WINMAC_KEYS="${SILVEX_TEST_KEYS:-}"
  export WINMAC_OUTPUT="$output" WINMAC_FIDELITYFX_METALFX=temporal
  export WINMAC_METALFX_FG=$(( fg > 1 )) WINMAC_FG_MULTIPLIER=$(( fg > 1 ? fg : 2 ))
  unset WINMAC_FRAME_RATE_START
  if (( rate )); then export WINMAC_FRAME_RATE="$rate"; fi
  # The intro and menus come before any generated frames, so a limit of 20 made them stutter. They cost
  # little: 30 there, and the limit above from the first drawn world on.
  if (( rate && rate < 30 )); then export WINMAC_FRAME_RATE_START=30; fi
  export WINMAC_DRAW_SCALE="$draw" WINMAC_TRAFFIC_DENSITY="$traffic" WINMAC_CROWD_DENSITY="$crowd"
  # Memory: a 16 GB Mac swaps, and the sound breaks, when old texture levels are kept as well.
  if (( $(/usr/sbin/sysctl -n hw.memsize 2>/dev/null || print 0) <= 17179869184 )); then export WINMAC_KEPT_MIPS_MB="${WINMAC_KEPT_MIPS_MB:-0}"; fi
  # The last step to the screen: MetalFX enlarges the finished picture to the screen's own pixels.
  # Without it macOS stretches 1080 lines over the whole panel, which looks soft.
  case "${SILVEX_SCREEN_SCALE:-1}" in
    1) unset WINMAC_METAL_DRAWABLE; export WINMAC_METAL_RETINA=1 WINMAC_METAL_PRESENT_FILTER="${WINMAC_METAL_PRESENT_FILTER:-metalfx}" ;;
    0) export WINMAC_METAL_DRAWABLE=game ;;
    *) fail 'Invalid screen scaling option.' ;;
  esac
  export WINMAC_METAL_FPS_OVERLAY="${WINMAC_METAL_FPS_OVERLAY:-1}"
  # No coloured specks around lights in dark scenes and near water.
  export WINMAC_METALFX_TEMPORAL_CLAMP="${WINMAC_METALFX_TEMPORAL_CLAMP:-1}"
  # The same picture and sound for less work, a shorter way through three steps: emptying the table of each path search,
  # the filters of the game's mixer, and waits between small GPU jobs. For the first two the engine compares the
  # game's own code byte for byte and leaves any other version alone.
  [[ "${SILVEX_SHORTCUTS:-1}" == [01] ]] || fail 'Invalid shortcuts option.'
  export WINMAC_PATH_TABLE="${WINMAC_PATH_TABLE:-${SILVEX_SHORTCUTS:-1}}" WINMAC_MIXER_FILTER="${WINMAC_MIXER_FILTER:-${SILVEX_SHORTCUTS:-1}}"
  export WINMAC_MTL4_CLAMP_BARRIER="${WINMAC_MTL4_CLAMP_BARRIER:-${SILVEX_SHORTCUTS:-1}}"
  # The game puts its 13 helper threads ahead of the few that every frame waits for. With four fast cores the
  # helpers take all of them, so there the few go first.
  local order=${SILVEX_THREAD_ORDER:-$(( $(/usr/sbin/sysctl -n hw.perflevel0.physicalcpu 2>/dev/null || print 8) <= 4 ))}
  [[ "$order" == [01] ]] || fail 'Invalid thread order option.'
  export WINMAC_THREAD_ORDER="${WINMAC_THREAD_ORDER:-$order}"
  # Keyboard and controller are one player.
  export WINMAC_ONE_PAD=1
  local cushion=${SILVEX_AUDIO_CUSHION_MS:-60}
  [[ "$cushion" == 0 || "$cushion" == [1-9][0-9] || "$cushion" == 100 ]] || fail 'Invalid audio buffer.'
  export WINMAC_AUDIO_CUSHION_MS="$cushion"
  # The game is an app of its own, with Silvex's icon. macOS turns Game Mode on for it in full screen.
  export SILVEX_TITLE='Silvex by @zidhuxd' WINMAC_APP=1 WINMAC_APP_NAME='Silvex Game' SILVEX_GAME_MODE="${SILVEX_FULLSCREEN:-0}"
  if [[ -f "$here/Silvex.icns" ]]; then export WINMAC_APP_ICON="$here/Silvex.icns"; fi
  export WINMAC_SUPPORT_DIR="${WINMAC_SUPPORT_DIR:-$HOME/Library/Application Support/Silvex}"
  export WINMAC_SKIP_LAUNCHER_BUILD=1
  print -r -- "$choice  output=$output  scale=$scale%  FG=${fg}x $method  rate=${rate}  draw=$draw  traffic=$traffic  crowd=$crowd  water=$water  shortcuts=${SILVEX_SHORTCUTS:-1}  order=$order"
}

# Physical buttons of the pad to the game's, kept in one marked block of the engine's own controls file.
write_buttons() {
  local file=$1 map=${SILVEX_BUTTONS:-ABXYLR} names=(a b x y lb rb) base=ABXYLR text='' i j
  [[ ${#map} == 6 && "${(j::)${(@os::)map}}" == ABLRXY ]] || map=$base
  if [[ "$map" == "$base" && ! -f "$file" ]]; then return 0; fi
  mkdir -p "${file:h}"
  [[ ! -f "$file" ]] || text=$(/usr/bin/sed '/^; Silvex buttons$/,/^; Silvex buttons end$/d' "$file")
  if [[ "$map" != "$base" ]]; then
    text+=$'\n; Silvex buttons'
    # Position i is the game's button, the letter there is the physical one.
    for i in {1..6}; do
      j=${base[(i)$map[i]]}
      text+=$'\n'"pad_$names[j] = ${(U)names[i]}"
    done
    text+=$'\n; Silvex buttons end'
  fi
  if [[ ! -f "$file" || "$text" != "$(<"$file")" ]]; then
    print -r -- "$text" > "$file.new" && mv -f "$file.new" "$file"
  fi
}

# Bring in the saves of the engine before this one, once. The originals stay where they are.
bring_saves() {
  local old="${engine:h}/WinMac-1.2/target/wineprefix-play" saves
  saves=$(if [[ -d "$old" && ! -L "$old" ]]; then export WINEPREFIX="$old"; fi; ./tools/macos/saves-folder.sh prepare) ||
    fail 'Could not prepare your saves. Nothing was changed. Free some disk space, then try again.'
  write_buttons "$saves/controls.ini"
}

# Keep saved app IDs stable. Interactive numbers always match the current cards.
public_choice() {
  case "$choice" in
    1) if [[ -f "$engine/.silvex-timing" ]]; then export SILVEX_PRESENT_HZ="${SILVEX_PRESENT_HZ:-40}"; fi
       choice=6 ;;
    2) choice=7 ;;
    3) choice=8 ;;
    4) choice=10 ;;
    5) choice=9 ;;
    *) fail 'Choose a preset from 1 to 5.' ;;
  esac
}

# Every file the seven patches touch is compared with what they should make of it. Nothing is changed.
check_source() {
  [[ -f "$engine/.winmac-root" && -x "$engine/tools/macos/repro-native.sh" ]] ||
    fail 'Missing WinMac-16GB. Follow the README or set WINMAC_ROOT to its directory.'
  # The ready-built engine is checked as one archive when it is installed, and needs no Git.
  [[ ! -f "$engine/.silvex-prebuilt" ]] && (( ! next )) || return 0
  git --version >/dev/null 2>&1 || fail "Git is missing. Run xcode-select --install, then try again."
  [[ $(git -C "$engine" rev-parse HEAD 2>/dev/null) == "$base" ]] ||
    fail 'This launcher expects the WinMac commit in the README. Use a separate checkout.'
  local scratch
  scratch=$(mktemp -d "${TMPDIR:-/tmp}/silvex-check.XXXXXXXX") || fail 'Could not make a temporary folder. Free some disk space, then try again.'
  { stack_scan "$engine" "$scratch" || stack_state=error } always { /bin/rm -rf -- "$scratch" }
  case "$stack_state" in
    current) ;;
    earlier)
      # From the shader cache patch on, an earlier source still plays. Before it, some Macs stop at a black screen.
      (( stack_was >= 3 || stack_was == 1 )) || fail 'Update WinMac in Setup before playing. For a manual install, see docs/manual-setup.md.'
      print 'This engine has the patches of an earlier Silvex. It still plays. Update WinMac in Setup for steadier frames.' ;;
    legacy)
      [[ "${SILVEX_FULLSCREEN:-0}" != 1 ]] ||
        fail 'Use Setup to install WinMac 1.2 with fullscreen, or disable Fullscreen.'
      print 'Legacy patch detected. Use G to toggle DRIVE. H and F11 require setup 1.2.' ;;
    partial)
      # The keyboard patch alone was enough for the first release, and its builds still play.
      if (( $#stack_missing == 6 )); then
        print 'Only the keyboard patch is applied. It plays. The other patches are in docs/manual-setup.md.'
        return 0
      fi
      fail "Not all patches are applied. Still missing, in this order: $stack_missing. See docs/manual-setup.md." ;;
    stock) fail 'WinMac has no Silvex patches yet. Apply them in the order in docs/manual-setup.md.' ;;
    error) fail 'Could not read the WinMac source. Check that its Git folder is complete.' ;;
    *) fail 'The WinMac source differs from the patches in this release. Undo your edits or use a separate checkout.' ;;
  esac
}

# has <file under target> <text>: the built file knows this setting.
has() { LC_ALL=C /usr/bin/grep -aqF -- "$2" "$engine/target/$1" 2>/dev/null }

check_runtime() {
  [[ -x "$engine/target/wine-cx/bin/wine" && -f "$engine/target/metal/x86_64-windows/winmac_metal.dll" &&
     -f "$engine/target/metal/x86_64-unix/winmac_metal.so" &&
     -f "$engine/target/x86_64-pc-windows-gnullvm/release/winmac.exe" ]] ||
    fail 'Complete upstream setup.sh before launching.'
  if (( next )); then
    [[ -x "$engine/target/release/winmac" && -f "$engine/target/metal/arm64-unix/winmac_metal.dylib" &&
       -d "$engine/target/wine-cx/lib/external/D3DMetal.framework" ]] ||
      fail 'The engine is incomplete. Choose Repair in Setup.'
    LC_ALL=C /usr/bin/grep -aqF 'SILVEX_SHADER_STATUS' "$engine/target/metal/x86_64-unix/winmac_metal.so" ||
      fail 'The engine is out of date. Choose Repair in Setup.'
    return 0
  fi
  /usr/bin/arch -x86_64 /usr/bin/true 2>/dev/null || fail 'Rosetta is missing. Run softwareupdate --install-rosetta, then try again.'
  if [[ "${SILVEX_PRESENT_HZ:-0}" != 0 || -e "$engine/.silvex-timing" ]]; then
    has metal/x86_64-unix/winmac_metal.so SILVEX_PRESENT_HZ || fail 'Update WinMac in Setup or disable frame pacing.'
  fi
  # A patched source with an older build plays the older build. Say so before the game opens.
  if [[ "${stack_state:-}" == current ]]; then
    has metal/x86_64-unix/winmac_metal.so silvex.samples && has metal/x86_64-unix/winmac_metal.so SILVEX_BINARY_ARCHIVE ||
      fail 'Your Metal bridge is older than the patches. Rebuild WinMac in Setup, or run setup.sh again.'
    has wine-cx/lib/wine/x86_64-unix/winecoreaudio.so SILVEX_AUDIO_CUSHION_MS && has wine-cx/lib/wine/x86_64-unix/ntdll.so SILVEX_WAIT_YIELD ||
      fail 'Wine was built before audio.patch, so the sound would break. Rebuild WinMac in Setup, or run setup.sh again.'
  elif [[ -f "$engine/.silvex-prebuilt" || ( "${stack_state:-}" == earlier && ${stack_was:-0} -ge 3 ) ]]; then
    has metal/x86_64-unix/winmac_metal.so SILVEX_BINARY_ARCHIVE ||
      fail 'Your Metal bridge is out of date. Rebuild WinMac in Setup or follow the manual upgrade guide.'
  fi
}

case "${1:-}" in
  --check-runtime)
    check_source
    check_runtime
    print 'WinMac runtime and keyboard patch checked.'
    exit 0 ;;
  --controls) if (( next )); then controls_next; else controls; fi; exit 0 ;;
  --check)
    check_source
    for n in 1 2 3 4 5; do (choice=$n; public_choice; if (( next )); then preset_next "$choice"; else preset "$choice"; fi); done
    print 'Patch and profiles checked. No game opened.'
    exit 0 ;;
  --help|-h)
    print -r -- 'Usage: ./Play\ Silvex.command [--preview | --check | --check-runtime | --controls | 1..5 [local-game.exe]]'
    exit 0 ;;
esac

menu="$here/menu.py"
if [[ "${1:-}" == "--preview" ]]; then
  exec /usr/bin/python3 -I -B "$menu" --preview
fi
if [[ $# == 0 && -t 0 && -t 2 && -z "${NO_COLOR:-}" && "${TERM:-dumb}" != dumb && -f "$menu" && -x /usr/bin/python3 ]]; then
  choice=$(/usr/bin/python3 -I -B "$menu") || exit 1
  [[ -n "$choice" ]] || exit 0
  printf '\033[1;38;5;86m  SILVEX   ·   PRESET %s\033[0m\n' "$choice"
  print 'Use only trusted files from a game you own. Wine can access your files.'
else
  print 'WinMac WASD  /  Apple Silicon'
  print 'Purchase your own game. Only use local files you trust and have permission to use.'
  print 'This launcher uses upstream Wine. It does not isolate applications from your files.'
  if (( next )); then smooth='864 x 480 '; else smooth='960 x 544 '; fi
  print '1  Native 40     768 x 432   no generated frames, lowest input delay'
  print "2  Smooth 1080   $smooth  generated frames, for 16 GB Macs and MacBook Air"
  print '3  Quality 1080 1152 x 656   generated frames, longer view and full shadows'
  print '4  Low Memory    768 x 432   720p picture and fewer textures, for when a Mac swaps or a game quits'
  print '5  Detail 1080  1264 x 720   the most the game can render, for Max and Ultra chips with 32 GB'
  print '1, 2, 3 and 5 show 1920 x 1080. K shows controls.'
  choice=${1:-}
  if (( ! $# )); then
    while true; do
      read -r 'choice?Choose 1 to 5, K for controls, or Return to cancel. ' || exit 0
      case "$choice" in
        k|K) if (( next )); then controls_next; else controls; fi ;;
        '') exit 0 ;;
        *) break ;;
      esac
    done
  fi
fi
(( $# <= 2 )) || fail 'Too many arguments. Quote paths that contain spaces.'
if [[ "${SILVEX_SAVED_ID:-0}" != 1 ]]; then public_choice; fi
if (( next )); then preset_next "$choice"; else preset "$choice"; fi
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
cd "$engine"
if (( next )); then
  /bin/rm -f -- target/pre(build|warm).????????(N.mh+24)
  bring_saves
  # Every shader the game lists, made once so that new places do not stutter. No game opens.
  if [[ "${SILVEX_PREPARE:-1}" == all ]]; then
    export WINMAC_PREWARM=pipelines WINMAC_PREWARM_WINDOW=0
    exec ./tools/macos/repro-native.sh "$exe"
  fi
  # Pipelines the last sessions needed are made before the game starts, not while it plays. On a first
  # start there are none yet.
  if [[ "${SILVEX_PREPARE:-1}" == 1 ]]; then
    WINMAC_PREWARM=recent WINMAC_PREWARM_WINDOW=0 ./tools/macos/repro-native.sh "$exe" || print 'Shaders are prepared as the game starts.'
  fi
else
  print 'F switches vehicle mode. G corrects the mode. Keep this window open while playing.'
fi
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

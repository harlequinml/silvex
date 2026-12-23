# Performance on Apple Silicon

What limits the frame rate, what each setting changes, and how to measure it. Figures marked *measured* come from a fanless MacBook Air M5 with 16 GB, sound on. Everything else is a starting point to test.

## What limits the frame rate

- **Heat, on a MacBook Air.** Flat out, the fast CPU cores fell from about 4.2 to 1.3 GHz within minutes *(measured)*. Then the game lags and the sound breaks. Silvex holds a MacBook Air to 16 rendered FPS in 3D play, so it stays above that point.
- **The CPU, as much as the GPU.** In the city the GPU was busy 62 to 79% of the time *(measured)*. Less render scale alone does not reach 40 FPS there.
- **Memory.** WinMac's 16 GB profile is Series S, whose picture is 1920 × 1080 at most. 1440p and 4K need the Series X profile of upstream WinMac and 24 GB or more.

| Setting | Rendered FPS | Shown FPS | Cost |
| --- | --- | --- | --- |
| Render scale | Up when the GPU is the limit | Same | Softer picture |
| Traffic, crowds, draw distance | Up when the CPU is the limit | Same | Emptier streets |
| Shadows and effects (`WINMAC_GRAPHICS_PRESET`) | Up | Same | Flatter light |
| 60 Hz frame generation | Slightly down | Up to 60 | About one rendered frame of delay |

## Presets

| | Render | Output | Shadows | Frame generation | Rendered / shown, *measured* |
| --- | --- | --- | --- | --- | --- |
| Native 40 | 768 × 432 | 1080p | Lightest | Off | 17.5 / 18 |
| Smooth 1080 | 960 × 544 | 1080p | Reduced | 60 Hz | 12.4 / 56 |
| Quality 1080 | 1152 × 656 | 1080p | Full | 60 Hz | 10.0 / 52 |
| Detail 1080 | 1440 × 816 | 1080p | Full | 60 Hz | Not measured |

One run of about three minutes each, averages of the hot part. Hot runs vary by up to 30%. All four use MetalFX Temporal, and `RAYS=0`: hardware rays cost too much on a 16 GB Mac.

## Launch from Terminal

The launcher sets every `WINMAC_*` value for a preset and checks it. For 16 GB, choose preset 2:

```bash
SILVEX_FULLSCREEN=1 "/Applications/Silvex.app/Contents/Resources/Play Silvex.command" 2 "/path/to/your game.exe"
```

For a Max or Ultra with 32 GB, use preset 4. These override a preset:

| Variable | Values | Meaning |
| --- | --- | --- |
| `SILVEX_OUTPUT` | `1280x720`, `1664x936`, `1920x1080` | Output size |
| `SILVEX_SCALE` | 40 to 100 | Render scale in percent |
| `SILVEX_SHARP` | 0 to 100 | MetalFX sharpness |
| `SILVEX_FG` | 0, 1 | Frame generation |
| `SILVEX_FG60` | 0, 1 | The 60 Hz display thread. 0 is WinMac's own frame generation |
| `SILVEX_FG60_REAL` | 0, 15 to 60 | Limit on rendered FPS in 3D play. 0 is no limit |
| `SILVEX_LIGHT_WORLD` | 0, 1 | Less traffic, fewer people, shorter view |
| `SILVEX_PRESENT_HZ` | 0, 30, 40 | Pacing with frame generation off |
| `SILVEX_AUDIO_CUSHION_MS` | 0, 10 to 200 | Sound buffer. 60 by default |

WinMac keeps the choices of its F10 menu in `settings.ini`, under `drive_c/users/crossover/AppData/Local/winmac/data/<title id>/` in the Wine prefix. Edit it only with the game closed:

```ini
[picture]
upscaler = temporal
frame_generation = on
frame_generation_cleanup = on
present_filter = linear
frame_counter = on
```

## FSR 4

The WinMac revision Silvex builds does not contain FSR 4, and ignores `WINMAC_FSR4`. [Upstream WinMac](https://github.com/sahib453/WinMac) does. Its notes give about 2.1 ms a frame for FSR 4 Lite against 0.4 ms for MetalFX Temporal at 1080p on an M5 Pro, and more on M1 to M4. It keeps thin things such as wires whole. Consider it there on a Pro or Max with GPU time to spare. On a 16 GB Mac or a MacBook Air, stay with MetalFX Temporal.

## Measure

1. Restart the game, wait until **Shaders** shows a clear queue, then play the same route for three minutes before you measure. A cool Mac flatters every setting.
2. Open **Graphics → Benchmark**, choose 60 seconds, press **Start Test** and drive the same streets again. Repeat three times.
3. Compare **rendered** FPS between settings. Shown FPS includes generated frames.
4. Keep a change if rendered FPS rises in all three runs, the 1% low does not fall, and the sound does not break.
5. Otherwise note the Mac, macOS version, preset, scene, both FPS figures and whether the Mac was hot.

## If it does not run well

1. Choose **Smooth 1080**.
2. Turn on **Lighter traffic and crowds**.
3. Lower the output to 936p, then 720p.
4. If controls feel late, choose **Native 40**. Generated frames add delay.
5. On other Macs without a fan, start with `SILVEX_FG60_REAL=16`.

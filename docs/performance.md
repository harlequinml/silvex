# Performance on Apple Silicon

What limits the frame rate, what each setting changes, and how to measure it. Figures marked *measured* come from a fanless MacBook Air M5 with 16 GB, sound on. Everything else is a starting point to test.

This page describes the engine that comes with Silvex 1.1 and later. If Silvex built the engine on your Mac, you have the previous one: it has 60 Hz frame generation in place of 2x, 3x and 4x.

## What limits the frame rate

- **The game's own CPU work.** The game is made for an Xbox, and Rosetta translates it as it runs. Outdoors, the thread that draws waited for the game for about half of each frame *(measured)*. Less render scale alone does not fix that.
- **Lighting.** Most graphics time goes to the game's lighting and other compute work, spread over dozens of passes. No single one is large *(measured)*.
- **New shaders.** The game lists 28,164 of them. A shader that is not ready is built the moment a scene first needs it, and that is a hitch. After half an hour of play about 5,900 were ready *(measured)*. **Shaders → Prepare all shaders** makes the rest before you play.
- **Heat, on a MacBook Air.** It has no fan. If the game renders all it can, the Mac slows down within minutes. Auto holds a MacBook Air to 20 rendered FPS in the game world for that reason. In the same story scene, 60 to 110 seconds after the first picture, a limit of 20 showed 29 to 39 FPS and a limit of 30 showed 24 to 29 *(measured, one run each)*. The intro and menus get no generated frames, so they run at 30.
- **Memory.** The game uses about 11 GB *(measured)*. About half of that is the memory the game expects to find in the console, which Silvex cannot make smaller. Close other large apps on a 16 GB Mac.

| Setting | Rendered FPS | Shown FPS | Cost |
| --- | --- | --- | --- |
| Lower render scale | Up when the GPU is the limit | Up with it | Softer picture |
| Lighter traffic and crowds | Up when the CPU is the limit | Up with it | Emptier streets |
| 2x, 3x or 4x frame generation | Slightly down | Up to 2, 3 or 4 times the rendered FPS | About one rendered frame of delay |
| Water on High or Ultra | Down when the GPU is the limit | Down with it | Ultra took about 46 ms of graphics time a frame where Standard took 35 to 37, in one story scene *(measured)* |
| Sharp full screen off | Slightly up | Up with it | Softer picture on a Retina display |
| Engine shortcuts, Frames first | Should go up when the CPU is the limit. Not measured in the game | Up with it | None known |
| Prepare all shaders | The same, with fewer hitches in new places | The same | 10 to 20 minutes and up to 3 GB, once |
| Maximum FPS, under Benchmark | Up. How far depends on the scene | Up with it | The softest picture and emptier streets |

## How a frame reaches your display

1. The game renders a small picture, such as 864 × 480.
2. MetalFX Temporal rebuilds it at 1920 × 1080 from several frames.
3. Frame generation makes the pictures in between, from the motion the game reports.
4. MetalFX Spatial enlarges the result to every pixel of the display. This is **Sharp full screen** in Graphics. With it off, macOS stretches 1080 lines over the display.

## Measured

Smooth 1080 with 2x and Auto, version 1.1, on a MacBook Air M5 with 16 GB:

| Scene | Rendered FPS | Shown FPS |
| --- | --- | --- |
| Story scenes | About 19.5 | About 39 |
| Open world | 11 to 16 | 22 to 31 |
| Worst 30 seconds, while new shaders were built | 7.5 | 14 |

One session of about five minutes, warm Mac, before Sharp full screen was added. No gap in the sound was longer than 44 ms. In later runs with the display locked, Sharp full screen added about 3 ms of graphics time a frame.

Low Memory lowers the load on the graphics chip more than it lowers memory. In the city the game still used about 10.4 GiB of graphics memory, against 10.3 to 11.2 GiB for Smooth 1080 *(measured on the engine built from source)*. The game stayed within its smaller texture budget, so some textures may look plainer.

### Less work for the same picture

The engine that comes with Silvex can do some steps in a shorter way. Silvex turns these on:

| Step | Effect | Measured by |
| --- | --- | --- |
| Emptying a table before each path search | 0.1 to 1.4 µs instead of 9 to 30 for each search | The engine's author, on an M5 |
| The filters in the game's sound mixer | About 3 to 6 times faster. They are a quarter to two fifths of the mixer's work | The engine's author, on an M5 |
| Waits between small jobs on the graphics chip | 2.3 ms instead of 15 to 16 for 1,000 jobs, with every result right | Silvex, on a MacBook Air M5 with 8 graphics cores, three runs of the engine's own test |
| What every frame waits for runs ahead of the game's 13 helper threads. Only on Macs with four fast cores or fewer | 73 ms instead of 81 a frame, in a stand-in for a busy frame | The engine's author, on a MacBook Air M5 |

None of them has been measured in the game itself yet. For the first two, the engine compares the game's own code byte for byte and leaves any other version alone. **Graphics → Speed** turns them off, so that you can compare in **Benchmark**.

### Every shader ahead of play

On a MacBook Air M5 that had played for half an hour, making the other 22,266 shaders took 7 minutes 15 seconds, 1.3 GB on disk and about 2.6 GB of memory. 28,141 of the 28,164 were made. The engine cannot make the other 23. A new game has to translate its shaders first. That took 9 minutes 42 seconds on the same Mac *(all measured)*.

- Reading a finished shader back takes about 1 ms of work. Building one took 0.15 s on average, with eight at a time.
- The same shaders fit the game at 720p, and with every screen effect off, so changing those needs no second run.
- A start takes no longer with all of them ready: checking the recent ones took 2 to 3 seconds before and after, with 0.03 GB more memory.

### Frame timing on the engine built from source

Every picture has a time to appear, and a thread waits for it. While the game ran, an ordinary wait on that thread ended 3.1 ms late in the middle case and up to 7.6 ms late. Waiting early and then spinning was worse: up to 91 ms late, because macOS pushes a thread aside that keeps spinning. A real-time wait was never more than 0.05 ms late, so the patches use that *(measured)*.

With the screen locked or the window covered nothing paces the display thread. It drew up to 400 pictures a second for nobody. It now stays near the refresh rate.

These did not help, and are left at WinMac's defaults: smaller texture and buffer heaps, giving back idle memory, leaving out the largest texture level, and running the game's background threads later. They were tried on this engine only. Memory stayed at about 11 GB with each of them.

Every preset was also played for about 85 seconds in version 1.2, into the same story scene, with the display locked. Rendered FPS near the end: Native 40 16, Quality 1080 13 to 14, Detail 1080 at 3x 12 (36 shown). None of them stopped. 4x has not been measured. All presets use `RAYS=0`: hardware rays cost too much on a 16 GB Mac.

## Launch from Terminal

The launcher sets every `WINMAC_*` value for a preset and checks it. Smooth 1080 is number 2:

```bash
SILVEX_FULLSCREEN=1 "/Applications/Silvex.app/Contents/Resources/Play Silvex.command" 2 "/path/to/your game.exe"
```

Native 40 is 6, Quality 1080 is 8, Detail 1080 is 9 and Low Memory is 10. Those are the numbers the app uses. Typed without `SILVEX_SAVED_ID=1`, 1 to 5 are the presets in the order the README lists them. These override a preset:

| Variable | Values | Meaning |
| --- | --- | --- |
| `SILVEX_OUTPUT` | `1280x720`, `1664x936`, `1920x1080` | Output size |
| `SILVEX_SCALE` | 40 to 100 | Render scale in percent. Held to what the game can start with: 66 at 1080p, 76 at 936p and 100 at 720p, or 62, 71 and 92 with Ultra water *(measured)* |
| `SILVEX_SHARP` | 0 to 100 | MetalFX sharpness |
| `SILVEX_FG` | 0, 1 | Frame generation |
| `SILVEX_WATER` | 0, 1, 2 | Standard, High or Ultra water |
| `SILVEX_DRAW` | 20 to 150 | View distance in percent |
| `SILVEX_TRAFFIC`, `SILVEX_CROWD` | 0 to 150 | Traffic and crowds in percent |
| `SILVEX_FG_MULTIPLIER` | 2, 3, 4 | Frames shown for each rendered one |
| `SILVEX_PRESENT_HZ` | 0, 20, 24, 30, 40, 60 | Most rendered FPS. 0 is Auto |
| `SILVEX_SCREEN_SCALE` | 0, 1 | MetalFX up to the display's own pixels |
| `SILVEX_LIGHT_WORLD` | 0, 1 | Less traffic, fewer people, shorter view |
| `SILVEX_FG_METHOD` | `flow`, `fast`, `motion`, `metalfx` | How generated frames are made. `flow` is Smart |
| `SILVEX_STEADY_EDGES`, `SILVEX_SMOOTH_LIGHT`, `SILVEX_SMOOTH_GLASS` | 0, 1 | Picture fixes. 0 by default, because they cost frames |
| `SILVEX_SCREEN_BLUR`, `SILVEX_DARK_CORNERS`, `SILVEX_HEAT_HAZE` | 0, 1 | The game's screen effects. 1 by default |
| `SILVEX_PLANTS`, `SILVEX_LIGHTING` | 0, 1 | Levels above Series S. 0 by default |
| `SILVEX_SHORTCUTS` | 0, 1 | Shorter ways through three of the engine's steps, for the same picture and sound. 1 by default |
| `SILVEX_THREAD_ORDER` | 0, 1 | What every frame waits for runs ahead of the game's helper threads. 1 by default with four fast cores or fewer |
| `SILVEX_PREPARE` | 0, 1, `all` | Shaders before the game starts: none, the recent ones, or `all` of them without starting the game. 1 by default |
| `SILVEX_TITLE` | Text | The name in the game window's title bar |
| `SILVEX_AUDIO_CUSHION_MS` | 0, 10 to 100 | Sound buffer. 60 by default |

WinMac keeps the choices of its F10 menu in `settings.ini`, next to your saves. A choice made there wins over Silvex. Set it to Default to give it back.

## Measure

1. Restart the game, wait until **Shaders** shows a clear queue, then play the same route for three minutes before you measure. A cool Mac flatters every setting.
2. Open **Graphics → Benchmark**, choose 60 seconds, press **Start Test** and drive the same streets again. Repeat three times.
3. Compare **rendered** FPS between settings. Shown FPS includes generated frames.
4. Keep a change if rendered FPS rises in all three runs, the 1% low does not fall, and the sound does not break.
5. Keep the display on. A locked Mac does less work, so its figures do not compare with normal play.

## If it does not run well

1. If it stutters in new places, choose **Shaders → Prepare all shaders** once.
2. Choose **Smooth 1080** and leave Frame rate on **Auto**.
3. Set **World detail** to **Light** and **Water detail** to **Standard**.
4. Turn off **Sharp full screen**, then lower the output to 936p or 720p. **Graphics → Benchmark → Maximum FPS** does all of this at once.
5. If controls feel late, choose **Native 40**. Generated frames add delay.

<p align="center"><img src="docs/icon.png" width="112" alt="Silvex icon"></p>

<h1 align="center">Silvex</h1>

<p align="center">A game launcher for Apple Silicon. It builds the WinMac compatibility layer, tunes the picture for your Mac and starts your own game.</p>

<p align="center"><a href="https://buymeacoffee.com/zidhuxd"><img src="https://img.shields.io/badge/Buy%20me%20a%20coffee-4A63F0?style=for-the-badge&logo=buymeacoffee&logoColor=white" alt="Buy me a coffee"></a></p>

![Silvex with a game selected and four picture presets](docs/silvex.png)

- **1080p with 60 Hz frame generation.** A display thread fills in the pictures between rendered frames.
- **Steady sound.** The sound gets its own share of the CPU, and a MacBook Air is kept from overheating.
- **Four presets**, a fine-tuning page and a benchmark that counts rendered frames separately from generated ones.
- **Controllers, keyboard and mouse**, with remapping and stick calibration.
- **Shader progress** and verified backups of your saves.

Silvex contains no game files. Bring your own copy, and only open programs you trust: Wine can access your files.

## Set up

You need an Apple Silicon Mac, macOS 15 or newer (macOS 26 for frame generation), and 15 GB free besides the game.

1. **Install Silvex.** Download the DMG from [Releases](https://github.com/zidhuship/silvex/releases/latest), open it and double-click **Silvex**. The app is not notarized by Apple, so macOS may block it the first time. If it does, open **System Settings → Privacy & Security** and choose **Open Anyway**, or [build it yourself](#build-from-source).
2. **Add your game.** Choose its folder or its main `.exe`.
3. **Click Set Up and Play.** Silvex downloads the WinMac source and builds it. The first build can take an hour. It asks for anything missing: Rosetta, [Homebrew](https://brew.sh) or Apple's [Game Porting Toolkit](https://developer.apple.com/games/game-porting-toolkit/), which you download from Apple yourself.
4. **Let the shaders finish.** The first minutes of a new game are slow while they compile. The Shaders page shows how many are left.

To build WinMac yourself, follow the [manual setup](docs/manual-setup.md).

## Presets

| | Render size | Output | Frame generation | Meant for |
| --- | --- | --- | --- | --- |
| **Native 40** | 768 × 432 | 1080p | Off | Lowest input delay |
| **Smooth 1080** | 960 × 544 | 1080p | 60 Hz | 16 GB Macs and MacBook Air |
| **Quality 1080** | 1152 × 656 | 1080p | 60 Hz | Full shadows |
| **Detail 1080** | 1440 × 816 | 1080p | 60 Hz | Max and Ultra with 32 GB |

Measured in city driving on a fanless MacBook Air M5 with 16 GB, after it was hot:

| | Rendered FPS | Shown FPS |
| --- | --- | --- |
| Native 40 | 17.5 | 18 |
| Smooth 1080 | 12.4 | 56 |
| Quality 1080 | 10.0 | 52 |

Generated frames make motion smoother. They do not make controls faster: those still answer at the rendered rate, about one frame later. The 40 in Native 40 is a target, and this Mac did not reach it. No other Mac has been measured. [How it works and how to measure](docs/performance.md)

**Full screen** uses macOS's own. macOS does not treat a Wine game as an app, so Game Mode does not start by itself. With Xcode installed, Silvex asks Apple's `gamepolicyctl` to turn it on while you play. That part has not been tested yet.

## Controls

| Key | On foot | Driving |
| --- | --- | --- |
| W A S D | Move | Gas, steer, brake |
| F | Get in | Get out |
| G | Switch to driving keys | Switch to walking keys |
| H | Driving keys on | |
| Space, Shift | Jump, sprint | |
| Mouse | Look, aim, fire | |
| E, Q, Tab | RB, cover, weapon wheel | E is the horn |
| Fn + F8, F10, F11 | Release the pointer, settings, full screen | |

If W walks when you want to drive, tap **G**. **Controls** in the app lists every key and remaps them.

## If something goes wrong

- **Lag or broken sound:** wait until the shader queue is clear, then choose Smooth 1080.
- **Controls feel late:** choose Native 40.
- **Black screen:** check that the count on the Shaders page still changes. If it does not, use **Setup → Check Setup**.
- **"WinMac source changed":** setup never overwrites your edits. Move `~/Library/Application Support/Silvex/Engines/WinMac-1.2` aside and set up again. Your saves are inside that folder, under `target/wineprefix-play`, so keep it.

[Report a problem](https://github.com/zidhuship/silvex/issues) with your Mac, macOS version, preset and scene. Do not attach game files.

## Build from source

You need Apple's Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/zidhuship/silvex.git
```

```bash
./silvex/Silvex/build.sh --dmg
```

The output shows where `Silvex.app` and the DMG are.

## Checks

```bash
./silvex/Silvex/Tests/check.sh
```

```bash
WINMAC_ROOT=/path/to/WinMac-16GB ./silvex/check.sh
```

The first tests the app. The second applies every patch to a temporary copy of WinMac. Neither starts a game.

## Credits and license

Silvex is made by [Sidharth S](https://github.com/zidhuxdev) and released under [GPL-3.0-or-later](LICENSE), without warranty.

It runs games through [WinMac](https://github.com/Dhwaj1108/WinMac-16GB) by its contributors. [NOTICE](NOTICE) lists what came from whom.

Silvex is not affiliated with Rockstar Games, Take-Two Interactive, Apple or Microsoft.

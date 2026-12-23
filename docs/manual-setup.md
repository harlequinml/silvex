# Set up WinMac manually for Silvex

For a guided installation, use [Quick start](../README.md#quick-start). Follow this guide if you want to build WinMac in your own folder and review each patch.

## WinMac source

Silvex uses [WinMac-16GB](https://github.com/Dhwaj1108/WinMac-16GB/tree/c5e5aa9f6ff596ead3bf9637c83151fe4a88ffa1) by the WinMac contributors. The commands below select the revision supported by Silvex. See the [credits and modification notice](../NOTICE) and [WinMac asset policy](https://github.com/Dhwaj1108/WinMac-16GB/blob/c5e5aa9f6ff596ead3bf9637c83151fe4a88ffa1/docs/asset-policy.md).

## Installation

The [pinned upstream setup](https://github.com/Dhwaj1108/WinMac-16GB/blob/c5e5aa9f6ff596ead3bf9637c83151fe4a88ffa1/setup.sh) targets Apple Silicon, macOS 15 or newer, Rosetta 2, Xcode Command Line Tools and [Homebrew](https://brew.sh/). This launcher uses the 16 GB profile. Allow about 15 GB for the first build, plus separate space for your own game and cache.

1. Get the [Game Porting Toolkit](https://developer.apple.com/games/game-porting-toolkit/) disk image directly from Apple. Leave it in Downloads. The pinned WinMac version specifies 4.0 beta 3 or newer.
2. Open Terminal in an empty folder for **two new, side-by-side checkouts**. Keep your existing WinMac installation separate.

```bash
git clone https://github.com/zidhuship/silvex.git
git clone https://github.com/Dhwaj1108/WinMac-16GB.git
git -C WinMac-16GB checkout --detach c5e5aa9f6ff596ead3bf9637c83151fe4a88ffa1
git -C WinMac-16GB apply --check ../silvex/wasd.patch
git -C WinMac-16GB apply ../silvex/wasd.patch
git -C WinMac-16GB apply --check ../silvex/shader-progress.patch
git -C WinMac-16GB apply ../silvex/shader-progress.patch
git -C WinMac-16GB apply --check ../silvex/studio.patch
git -C WinMac-16GB apply ../silvex/studio.patch
git -C WinMac-16GB apply --check ../silvex/metal-cache.patch
git -C WinMac-16GB apply ../silvex/metal-cache.patch
git -C WinMac-16GB apply --check ../silvex/performance.patch
git -C WinMac-16GB apply ../silvex/performance.patch
git -C WinMac-16GB apply --check ../silvex/audio.patch
git -C WinMac-16GB apply ../silvex/audio.patch
git -C WinMac-16GB apply --check ../silvex/smooth.patch
git -C WinMac-16GB apply ../silvex/smooth.patch
./silvex/Play\ Silvex.command --check
```

3. Check that the last line says **Patch and profiles checked**. Review the upstream setup script before running it. It installs missing build tools through Homebrew and builds Wine, WinMac and the Metal bridge. The first build may take about an hour.

```bash
(cd WinMac-16GB && ./setup.sh && touch .silvex-studio .silvex-timing .silvex-audio .silvex-smooth .silvex-metal-ir)
```

4. From the same parent folder, check that the runtime files and the keyboard patch are present. This check leaves your game closed.

```bash
./silvex/Play\ Silvex.command --check-runtime
```

5. When you see **WinMac runtime and keyboard patch checked**, [open Silvex](../README.md#quick-start) or use the Terminal launcher below. In Terminal, pick a preset with **1–4** or **↑ ↓**, press **Return**, then select your own compatible executable. Leave Terminal open while playing.

```bash
./silvex/Play\ Silvex.command
```

> [!WARNING]
> Only open executables you trust. This launcher uses the upstream Wine environment, which can access your files. It does not provide a security sandbox.

[Controls](../README.md#controls) · [Troubleshooting](../README.md#troubleshooting) · [Verify or remove the patch](../README.md#verify-or-remove-the-patches)

## Return to stock WinMac

Close the game. From the same parent folder, reverse the patches in this order. Stop if a check fails, and keep your edits.

```bash
for p in smooth audio performance metal-cache studio shader-progress wasd; do git -C WinMac-16GB apply --reverse --whitespace=nowarn ../silvex/$p.patch || break; done
```

Remove the empty `.silvex-*` marker files and run `./setup.sh` again. Your saves stay where they are.

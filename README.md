<p align="center"><img src="banner.png" alt="Smash Portable" width="100%"></p>

# Smash Portable

Super Smash Bros. Ultimate 13.0.5 as an offline Windows program that runs from a folder or a USB stick, built once
on your PC from your own copy of the game. Download the ZIP, unpack it, point it at your game files, and play.
No launcher, no updates, no online. Built on [OpenSmash-Ultimate](https://github.com/OpenSmash-Ultimate/OpenSmash-Ultimate).

## Download

**[Smash-Portable-v1.0.0.zip](../../releases/latest)** (about 95 MB) from the Releases page, under Assets.

Take that file, not GitHub's "Source code (zip)" or the green Code button: those hold only this page's files,
without the Python, compiler and tools that the setup needs.

## Getting started

1. Unpack the ZIP onto a drive with about **45 GB free**. The PC's own drive is fastest; the finished folder
   (about 22 GB) can be copied to a USB stick afterwards and played on any PC.
2. Run **start.bat**.
3. The first time, it asks for the folder with your game files: the game, its 13.0.5 update and your DLC (.nsp or
   .xci), and your console's keys (prod.keys and title.keys, best in a folder named `keys` next to them).
4. It then sets the game up, once: the compiler's Microsoft part (about 300 MB) comes straight from Microsoft, whose
   license is shown first; everything else is in the ZIP. This takes 30 minutes to a few hours. Closed half-way,
   the next start.bat carries on where it stopped.
5. From then on, start.bat starts the game.

Run **Prepare Shaders.bat** once on each PC before playing: the fights then run smoothly from the first match.

## What you need

- Windows 10 or 11 (64-bit) and a current graphics driver
- Your own dump of Super Smash Bros. Ultimate with the 13.0.5 update (DLC optional) and your console's keys
- About 45 GB free while setting up, and the internet once

## What it does

- **Portable and offline**: the game, its saves (`save\`) and its settings (`config\`) all stay in the folder.
- **Mods**: put mod ZIPs into `mods\` (ARCropolis is built in); move a mod to `mods\off` to turn it off.
- **Unlock All Fighters.bat**: unlocks every fighter, and on request every fighter in World of Light too.
- **Controllers**: every pad is a player of its own, the keyboard plays too; pads that Windows drops or that stop
  reacting are found again by themselves.
- **Graphics**: Direct3D 11 or Vulkan, chosen for the graphics card; shaders prepared ahead of time.

### Fixes over OpenSmash

- Direct3D 11 on NVIDIA: water, mist and other effects no longer glare green or cyan when a fighter's or an attack's
  light is near (the point-light shaders are compiled with fxc's optimiser; OpenSmash #569).
- Direct3D 11: no more frame-time dips from shaders being put away and loaded again every minute (OpenSmash #624).
- Intel graphics with Vulkan: no crash while the pipeline cache is saved.
- Controllers that SDL lost or froze are found again.

Every change is listed in [CHANGES.md](CHANGES.md); the ZIP holds OpenSmash's full source with these changes.

## Not included

No game files, keys or save data. You need your own legally obtained copy of the game and your own console's keys.

## Credits and license

Smash Portable is built on [OpenSmash-Ultimate](https://github.com/OpenSmash-Ultimate/OpenSmash-Ultimate) and is
released, like it, under the [GPL-3.0-or-later](LICENSE). All credit for the game's recompilation goes to the
OpenSmash-Ultimate project. Included: [ARCropolis](https://github.com/Raytwo/ARCropolis) (GPL-3.0), Python (PSF
License), LLVM (Apache-2.0 with LLVM exceptions), SDL3 (zlib), glslang (BSD-3-Clause).

Smash Portable is not affiliated with or endorsed by Nintendo. Super Smash Bros. is a trademark of Nintendo.

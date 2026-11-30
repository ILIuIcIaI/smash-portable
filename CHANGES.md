# Smash Portable's changes to OpenSmash

This folder is OpenSmash-Ultimate's source (https://github.com/OpenSmash-Ultimate/OpenSmash-Ultimate, GPL-3.0-or-later),
as it was on 2026-11-26 (revision 657a4d06b0ea42e9399b73deeffe1bcabd137b8c), with only what building the game needs:
`tools/`, `runtime/`, `ssbu-recomp/runtime/`, `third_party/`, `media/`, `locales/`. Its launcher, installer, online
parts, tests and guides are left out. All credit for the game's recompilation goes to the OpenSmash-Ultimate project.

Smash Portable changed these files:

- `runtime/gpu_vk.c`: on Intel graphics, the Vulkan pipeline cache is saved only while no pipeline is being built
  (Intel's driver crashed in `vkGetPipelineCacheData` while another thread compiled), and an unchanged cache is not
  saved again. A read-write lock (`pc_lock`) is taken shared around `vkCreateGraphicsPipelines` /
  `vkCreateComputePipelines` and exclusive around the save on Intel.
- `runtime/hle_pad.c`: XInput pads that SDL lost are found again. SDL 3.4 reads XInput's pads afresh only when Windows
  reports a HID device coming or going (at once, then 300 ms and 2 s later), so a wired pad that dropped off USB for a
  moment, or came back in XInput only after those reads, stayed lost. A thread asks XInput which pads are there once a
  second (`xw_thread`); when XInput has more pads than SDL reads for 3 s, SDL's gamepads are started again
  (`sdl_restart`), at most once for each set of XInput pads. Each XInput pad SDL drops is logged with whether XInput
  still had it, and connects and drops carry the time. A pad SDL keeps but no longer reads is found too (an Xbox Elite 2
  over Bluetooth stayed SDL's `XInput#0` with frozen values after Windows had lost it for a moment): when XInput's pad
  n has changed at least 10 times and for 2 s since SDL's `XInput#n` last changed, SDL's gamepads are started again
  (`xw_frozen`; again after 10, 20, 40, then every 60 s while it stays so). `SSBU_TEST_SDL_FREEZE=<s>` stops SDL's
  reading <s> seconds after the start, to test it.
- `runtime/gpu_shader_cache.h`: Direct3D 11's dispatch-loop programs that read the point lights (constant bank 14) are
  compiled with fxc's optimiser (`D3DCOMPILE_OPTIMIZATION_LEVEL1`) instead of without it. From the unoptimised bytecode
  NVIDIA's driver (seen on a GeForce RTX 5070 Ti, driver 610.88) computes their light colour wrong: water, mist and
  other effects glared green or cyan whenever a fighter's or an attack's light was near (Kongo Falls, New Pork City,
  Yoshi's stages). The same as OpenSmash's open #569, where the Battlefield pond turned purple; there all dispatch-loop
  programs were to be optimised, which made cold compiles about 7 times slower, so here only the point-light ones are
  (about one program in ten; about 2 s instead of 0.3 s each, once, as the cache keeps it). `SSBU_LIGHT_OPT=0`: as
  OpenSmash. Cache files compiled before keep their name: a cache from before is renewed with
  `runtime-fix\fix_light_cache.ps1` (the old files are moved aside and compiled again by the ahead-of-time compiler).
- `runtime/gpu_d3d11.c`: OpenSmash's #624 of 2026-11-27, taken over: only the game's own shader programs count toward
  `SSBU_SHADER_KEEP`. The start's thousands of prepared but not yet used programs were counted too, so the game put
  its recently used programs away every minute and loaded each again at its next use (15-16 ms: dips in the
  frame-time graph, the more often the bigger the shader cache grew). `SSBU_SHADER_KEEP_PREWARM=1`: as before.
- `runtime/gpu_window.c`: the window is called "Smash Portable".
- `media/opensmash.ico`: Smash Portable's own icon (the start windows' ASCII Smash ball, small), which the build puts
  into the game program, in place of OpenSmash's.
- `tools/std_plugins.py`: only ARCropolis (GPL-3.0) is listed, and a plugin already in `skyline/plugins` with the
  release's SHA-256 is not downloaded again. The other standard plugins have no licence that allows passing them on.
- `tools/build_game.py`: with `SMASH_PORTABLE` set, the Discord files are not fetched (Smash Portable is offline).

Added for the build, so that nothing but Microsoft's part is downloaded:

- `deps/python`: CPython 3.12 (PSF License) with pycryptodomex and zstandard (BSD).
- `deps/llvm`: LLVM's clang-cl, lld-link and llvm-lib (Apache-2.0 with LLVM exceptions).
- `deps/SDL3`: SDL3's headers and x64 library (zlib).
- `build/ssbu_glslang.dll`: OpenSmash's prebuilt Vulkan shader translator (glslang BSD-3-Clause, SPIRV-Tools Apache-2.0).
- `skyline/plugins/libarcropolis.nro` and `dump/skyline/sd/ultimate/arcropolis/resources`: ARCropolis 4.1.1 (GPL-3.0,
  https://github.com/Raytwo/ARCropolis).

Not included, and downloaded by the setup from Microsoft (`tools/msvc_deps.py`, which shows the license first):
Microsoft's C runtime and Windows SDK, whose license does not allow passing them on.

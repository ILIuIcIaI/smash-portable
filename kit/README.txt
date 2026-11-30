SMASH PORTABLE
==============

Super Smash Bros. Ultimate 13.0.5 (OpenSmash build), offline, running from this folder.
No launcher, no updates, no online. Needs Windows 10/11 (64-bit) and a current graphics driver.

First start
-----------
A new Smash Portable download holds no game: Start.bat first makes it from YOUR copy of the game, once, in a
window of its own (tools\setup.ps1). It needs:
  - the game dumped from your own Switch, with its 13.0.5 update (.nsp or .xci), and your DLC if you have any,
    in one folder (loose, or in folders of their own such as Game, Update, DLC);
  - your console's keys, prod.keys and title.keys: best in a folder named "keys" next to the game files;
  - about 45 GB free on the drive this folder is on (the finished folder is about 22 GB);
  - once, the internet: the compiler's Microsoft part (about 300 MB) comes straight from Microsoft, whose license
    the setup shows first. Everything else the build needs is in the setup folder.
It takes 30 minutes to a few hours. Closed half-way, the next Start.bat carries on where it stopped.
Tip: set it up on the PC's own drive (faster), then copy the finished folder to a stick.

Files
-----
Start.bat                 Starts the game.
Prepare Shaders.bat       Run once per PC before playing (3-5 minutes): checks the PC, unpacks all ready-made shaders
                          onto it (about 5 GB in %LOCALAPPDATA%\SmashPortable) and, with Vulkan, builds a quick
                          first set of the graphics card's pipelines: the menus, what every fight needs, and the
                          fighters and stages played on this PC so far. The rest is built while playing.
Prepare ALL Shaders.bat   Like Prepare Shaders, but builds EVERY graphics pipeline OpenSmash knows (about 18,000:
                          every fighter, stage and Final Smash, from media\vulkan_pipelines.warm). Takes half an
                          hour or more on weak graphics. It works in chunks of 1,000 and saves each one: close it
                          whenever you like, the next run (of either one) skips what is done.
Remove Shaders.bat        Removes the shaders and pipelines from the PC again.
Unlock All Fighters.bat   Unlocks every base-game fighter in the save. Close the game first.
                          Then it asks (Y/N) whether World of Light's fighters (Spirits > Adventure) are
                          unlocked too, in every adventure save file started; the progress on its map stays.
                          A backup of the save goes to save_backups\.

Folders
-------
mods\           Mods: put their zips in here (see Mods below). Made again, empty, when it is missing.
save\           The save data. Delete this folder for a fresh game.
save_backups\   Backups made by Unlock All Fighters.bat.
config\         Settings (display.ini, controllers.ini). Esc in the game opens the settings menu.
                portable.ini: wait_for_pipelines (0 = no freezes, an effect may be missing for a moment
                the first time; 1 = always drawn right, but the first time can freeze for seconds).
build\          The game program. build\play.log is the log of the last start; the 5 starts before it
                are in the hidden folder build\_previous_logs (the oldest goes by itself).
reports\        Crash and freeze reports, the shader runs' logs, starts.log (one line per start) and mods.log.
dump\           The game data. Do not change.
shader\         The packed shaders that Prepare Shaders.bat unpacks.
setup\          (hidden, once set up) OpenSmash's source and the build tools the setup used.

Keyboard and mouse
------------------
A controller works as usual. Without one (or together with one), player 1 plays with:
  Move ............ W A S D        (a direction runs; S drops through a platform)
  Attack (A) ...... J  or left mouse button      (direction + attack at the same time = smash attack)
  Special (B) ..... K  or right mouse button
  Jump ............ Space or I     (W jumps too)
  Shield .......... L  or Left Shift or forward side mouse button
  Grab ............ O  or E or back side mouse button
  Walk / tilts .... hold Left Ctrl with a direction
  Smash stick ..... arrow keys
  Taunts .......... 1 2 3 4        Pause: Enter or P     Settings menu: Esc
Change the keys in config\controllers.ini ([keyboard]) or in the game: Esc > Controllers > Keyboard keys.

Playing together
----------------
- Up to 8 players. Every controller is a player of its own: the first one plugged in is player 1, the next player 2...
- The keyboard (and mouse) becomes the player after the controllers plugged in when the game starts, so it never
  controls the same fighter as a controller (config\portable.ini: keyboard_player).
- Best plug the controllers in before Start.bat. A controller plugged in later becomes the next free player, which
  can be the keyboard's: then fix it in the game with Esc > Controllers > Keyboard player.
- F2 in the game shows which controller is which player.
- To choose the order: Esc > Controllers > Switch player..., then everyone presses A on their controller in turn.
- On the character select screen, each player joins with their own controller, as on the Switch.

Mods
----
- Put mods into the mods folder just as they come: a .zip (or .7z / .rar). Then Start.bat.
  A new zip is unpacked once (a small window shows it), then the game starts. The zip stays as it is; its unpacked
  copy goes into the hidden folder mods\_unpacked, so the mods folder shows only the zips.
  A folder with an already unpacked mod works too.
  (The help file "HOW TO ADD MODS.txt" is in the mods folder only while it has no mods.)
- Every mod in the folder is on. To turn one off, move it into mods\off. To remove one, delete its zip (its
  unpacked copy goes at the next start).
- Two mods change the same file: the one later in the alphabet wins.
- Take your mods along: cut the whole mods folder out and put it into another Smash Portable. A Smash Portable
  without a mods folder makes a new, empty one: no mods.
- Works: mods made of files (the ARCropolis kind): skins on the usual 8 costume slots, stages, music, effects, menus.
  Not loaded: mods with code plugins (.nro files: new movesets, new characters); those need the full OpenSmash.
  reports\mods.log lists what was loaded at the last start, and why a mod was not.

Tips
----
- Laptops: plug in the charger. On battery the game can become unplayable.
- The first matches on a new PC: an effect can be missing for a moment the first time it appears,
  while the graphics card builds it. The game remembers it; Prepare Shaders.bat builds it ahead next time.
- The folder can be moved to another drive or PC; Start.bat fixes the paths by itself.
- With Vulkan, the game builds pipelines ahead at each start only as far as the PC's free memory allows (the rest
  come out of the prepared cache at their first use). Closing big programs (browsers) before playing leaves it more.
- A controller that drops out during play (a cheap or loose wired one): the game finds it again by itself within a
  few seconds, also when it comes back after being plugged in again. build\play.log says for each drop whether
  Windows had lost it too ("gone from XInput too": then its cable, its USB port or the controller itself is the cause;
  try another USB port, best not next to the stick) or only the game ("XInput still has it"). A controller that is
  still there but no longer moves your fighter (seen with an Xbox controller over Bluetooth) is started again by
  itself once you have moved it for 2 seconds.
- The game program (build\ssbu.exe) is OpenSmash's, with two Smash Portable fixes: on Intel graphics the pipeline cache
  is saved only while no pipeline is being built (Intel's driver crashed otherwise), and not saved again unchanged;
  and an Xbox-type (XInput) controller the game lost, or no longer reads, is found again (above).

Made from OpenSmash
-------------------
Smash Portable is OpenSmash-Ultimate (https://github.com/OpenSmash-Ultimate/OpenSmash-Ultimate) packed to run from one
folder, offline, with start scripts of its own. Recompiling the game is entirely OpenSmash's work. The setup folder
holds the OpenSmash source the game is built from (GPL-3.0-or-later) and SMASH-PORTABLE-CHANGES.md, which lists what
Smash Portable changed in it. Smash Portable is not affiliated with Nintendo or with the OpenSmash project.
The finished folder holds your own copy of the game: keep it to yourself.

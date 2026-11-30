@echo off
title Smash Portable - Unlock All Fighters
rem Unlocks every base-game fighter in the save (the DLC fighters are unlocked already), then asks (Y/N) whether
rem World of Light's fighters (Spirits > Adventure) are unlocked too, in every adventure save file in use.
rem Start the game once until the main menu and close it first. A backup goes to save_backups.
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\Unlock-All-Fighters.ps1" %*
echo.
pause

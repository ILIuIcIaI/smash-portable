@echo off
title Smash Portable - Prepare Shaders
rem Puts all shaders on this PC, ready (once per PC), so nothing stutters while playing.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\shaders_prepare.ps1"
pause

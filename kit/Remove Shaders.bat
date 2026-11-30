@echo off
title Smash Portable - Remove Shaders
rem Removes the prepared shaders from this PC again.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\shaders_remove.ps1"
echo.
pause

@echo off
title Smash Portable - Prepare ALL Shaders
rem Builds EVERY shader and graphics pipeline OpenSmash knows (every fighter, stage and Final Smash), however long it takes.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\shaders_prepare.ps1" -All
pause

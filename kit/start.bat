@echo off
rem Starts Smash Ultimate from this folder (offline, no launcher). Save data: the save folder; delete it for a fresh game.
start "" /min powershell -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0tools\start.ps1"

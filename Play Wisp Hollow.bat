@echo off
rem Starts Wisp Hollow at full quality with Godot 4.7.2 (put Godot_v4.7.2-stable_win64.exe in the engine folder).
cd /d "%~dp0"
if not exist "engine\Godot_v4.7.2-stable_win64.exe" (
  echo Godot 4.7.2 was not found in the "engine" folder.
  echo Download Godot_v4.7.2-stable_win64.exe from https://godotengine.org/download/archive/ and put it there.
  pause
  exit /b 1
)
if not exist "game\.godot\imported" (
  echo First run: importing the game's assets, this takes a few minutes...
  "engine\Godot_v4.7.2-stable_win64.exe" --headless --path game --import
)
start "" "engine\Godot_v4.7.2-stable_win64.exe" --path game

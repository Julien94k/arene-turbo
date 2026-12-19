@echo off
rem Lance le jeu. Godot 4.7 est cherché dans godot\, puis dans la variable GODOT, puis dans le PATH.
chcp 65001 >nul
if not defined GODOT for %%f in ("%~dp0godot\Godot_v4.7*_win64.exe") do set "GODOT=%%~f"
if not defined GODOT for %%f in (godot.exe) do set "GODOT=%%~$PATH:f"
if not defined GODOT (
    echo Godot 4.7 introuvable. Le télécharger sur https://godotengine.org et le placer dans le dossier godot\
    pause
    exit /b 1
)
if not exist "%~dp0.godot\imported" (
    echo Premier lancement : import des images et des sons...
    "%GODOT%" --headless --path "%~dp0." --import >nul 2>&1
)
start "" "%GODOT%" --path "%~dp0."

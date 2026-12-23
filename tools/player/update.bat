@echo off
rem Updates the game in this folder. The last line is read as a whole, so this file can be replaced while it runs.
setlocal
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0update.ps1" %* & if errorlevel 1 (pause & exit /b 1) else exit /b 0

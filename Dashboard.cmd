@echo off
powershell.exe -NoProfile -File "%~dp0stream.ps1" dashboard watch
if errorlevel 1 pause

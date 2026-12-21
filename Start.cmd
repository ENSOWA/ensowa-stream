@echo off
powershell.exe -NoProfile -File "%~dp0stream.ps1" start
if errorlevel 1 (
  pause
  exit /b 1
)

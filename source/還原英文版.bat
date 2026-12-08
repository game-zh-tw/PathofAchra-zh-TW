@echo off
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0zh_patch.ps1" -Restore
pause

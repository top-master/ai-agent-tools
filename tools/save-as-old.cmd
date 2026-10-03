@echo off
powershell.exe -ExecutionPolicy Bypass -File "%~dp0save-as-old.ps1" %*

pause

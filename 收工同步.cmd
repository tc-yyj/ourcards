@echo off
setlocal
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\sync.ps1" -Action Publish
set "syncExit=%errorlevel%"
pause
exit /b %syncExit%

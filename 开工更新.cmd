@echo off
setlocal
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\sync.ps1" -Action Update
set "syncExit=%errorlevel%"
pause
exit /b %syncExit%

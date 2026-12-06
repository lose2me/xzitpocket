@echo off
setlocal
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Manage-Xzitpocket-Emulators.ps1" -Action ResetApps %*
exit /b %errorlevel%

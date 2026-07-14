@echo off
setlocal
set "CLAUDEX_DEFAULT_MODEL=claude--sonnet"
set "CLAUDEX_DEFAULT_EFFORT=medium"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0claude-gpt-router.ps1" %*
exit /b %ERRORLEVEL%

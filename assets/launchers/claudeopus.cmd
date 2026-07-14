@echo off
setlocal
set "CLAUDEX_DEFAULT_MODEL=claude--opus"
set "CLAUDEX_DEFAULT_EFFORT=high"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0claude-gpt-router.ps1" %*
exit /b %ERRORLEVEL%

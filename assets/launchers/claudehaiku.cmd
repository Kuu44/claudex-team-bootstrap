@echo off
setlocal
set "CLAUDEX_DEFAULT_MODEL=claude--haiku"
set "CLAUDEX_DEFAULT_EFFORT=low"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0claude-gpt-router.ps1" %*
exit /b %ERRORLEVEL%

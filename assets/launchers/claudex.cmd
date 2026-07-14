@echo off
setlocal
set "CLAUDEX_DEFAULT_MODEL=codex--terra"
set "CLAUDEX_DEFAULT_EFFORT=medium"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0claude-gpt-router.ps1" %*
exit /b %ERRORLEVEL%

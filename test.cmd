@echo off
setlocal
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0tests\Test-Static.ps1" || exit /b %ERRORLEVEL%
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0tests\Test-SettingsMerge.ps1" || exit /b %ERRORLEVEL%
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0tests\Test-ModelDiscovery.ps1" || exit /b %ERRORLEVEL%
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0tests\Test-HookLifecycle.ps1" || exit /b %ERRORLEVEL%
exit /b 0

@echo off
setlocal

net session >nul 2>&1
if %errorLevel% neq 0 (
    powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)

rem MySQL is stopped via mysqladmin (clean shutdown). Elevation keeps the
rem taskkill fallback working when mysqld itself was started elevated.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0win_stop_all_silent.ps1"
exit /b %errorLevel%

@echo off
setlocal

net session >nul 2>&1
if %errorLevel% neq 0 (
    powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)

rem MySQL runs as a plain mysqld --console process, not a Windows service.
rem Elevation is needed because the MySQL data files are only writable by
rem administrators and SYSTEM on this machine.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0win_start_all_silent.ps1"
exit /b %errorLevel%

@echo off
setlocal

net session >nul 2>&1
if %errorLevel% neq 0 (
    powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)

echo Stopping UniFileHub services...
echo.

rem Stop MySQL first, with a clean shutdown via mysqladmin. Killing the
rem UniFileHub-MySQL window instead would force-kill mysqld and cause
rem crash recovery on the next start.
echo Stopping MySQL...
powershell -NoProfile -ExecutionPolicy Bypass -Command "if (-not (Get-Process -Name mysqld -ErrorAction SilentlyContinue)) { Write-Host 'mysqld is not running.' } else { Write-Host 'Requesting clean mysqld shutdown via mysqladmin...'; & 'D:\MySQL\bin\mysqladmin.exe' --host=127.0.0.1 --port=3306 --user=root --password=Mysql20039248 shutdown *> $null; $deadline=(Get-Date).AddSeconds(45); while((Get-Date) -lt $deadline -and (Get-Process -Name mysqld -ErrorAction SilentlyContinue)) { Start-Sleep -Milliseconds 500 }; if (Get-Process -Name mysqld -ErrorAction SilentlyContinue) { Write-Host 'mysqld did not exit, force-killing...'; & taskkill.exe /IM mysqld.exe /T /F *> $null } else { Write-Host 'MySQL stopped.' } }"

powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$titles=@('UniFileHub-MySQL','UniFileHub-UserInfo','UniFileHub-SharedFile','UniFileHub-FIleHistory','UniFileHub-PersonalDrive','UniFileHub-ClipboardSync','UniFileHub-Discovery'); Get-CimInstance Win32_Process | Where-Object { $_.Name -eq 'cmd.exe' -and $_.CommandLine } | ForEach-Object { $cmd=$_.CommandLine; foreach($title in $titles){ if($cmd -like ('*title ' + $title + '*')){ & taskkill.exe /PID $_.ProcessId /T /F *> $null; break } } }"

powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$ports=@(5000,5001,5002,5005,5006); foreach($port in $ports){ Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue | ForEach-Object { if($_.OwningProcess -and $_.OwningProcess -ne $PID){ & taskkill.exe /PID $_.OwningProcess /T /F *> $null } } }"

powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$udpports=@(15000); foreach($port in $udpports){ Get-NetUDPEndpoint -LocalPort $port -ErrorAction SilentlyContinue | ForEach-Object { if($_.OwningProcess -and $_.OwningProcess -ne $PID){ & taskkill.exe /PID $_.OwningProcess /T /F *> $null } } }"

echo.
echo UniFileHub services have been stopped.

@echo off
setlocal

net session >nul 2>&1
if %errorLevel% neq 0 (
    powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)

set "ROOT_DIR=%~dp0.."
set "MYSQLD_EXE=D:\MySQL\bin\mysqld.exe"
set "MYSQL_INI=D:\MySQL\my.ini"

echo Starting UniFileHub Python services from %ROOT_DIR%
echo.

netstat -ano | findstr "LISTENING" | findstr /C:":3306 " >nul 2>&1
if %errorLevel% equ 0 (
    echo MySQL is already listening on port 3306, skipping mysqld start.
    goto mysql_ready
)

echo Starting MySQL in the UniFileHub-MySQL window...
start "UniFileHub-MySQL" cmd /k "title UniFileHub-MySQL && ""%MYSQLD_EXE%"" --defaults-file=""%MYSQL_INI%"" --console"

echo Waiting for MySQL to accept connections on port 3306...
set /a MYSQL_WAIT_SECONDS=0
:wait_mysql
ping -n 2 127.0.0.1 >nul
netstat -ano | findstr "LISTENING" | findstr /C:":3306 " >nul 2>&1
if %errorLevel% equ 0 goto mysql_ready
set /a MYSQL_WAIT_SECONDS+=1
if %MYSQL_WAIT_SECONDS% lss 30 goto wait_mysql
echo Warning: MySQL did not open port 3306 within 30 seconds. Check the UniFileHub-MySQL window.

:mysql_ready
echo MySQL is ready on port 3306.
echo.

start "UniFileHub-UserInfo" cmd /k "title UniFileHub-UserInfo && cd /d ""%ROOT_DIR%\UserInfo"" && python app.py"
start "UniFileHub-SharedFile" cmd /k "title UniFileHub-SharedFile && cd /d ""%ROOT_DIR%\SharedFile"" && python app.py"
start "UniFileHub-FIleHistory" cmd /k "title UniFileHub-FIleHistory && cd /d ""%ROOT_DIR%\FIleHistory"" && python app.py"
start "UniFileHub-PersonalDrive" cmd /k "title UniFileHub-PersonalDrive && cd /d ""%ROOT_DIR%\PersonalDrive"" && python run.py"
start "UniFileHub-ClipboardSync" cmd /k "title UniFileHub-ClipboardSync && cd /d ""%ROOT_DIR%\ClipboardSync"" && python app.py"
start "UniFileHub-Discovery" cmd /k "title UniFileHub-Discovery && cd /d ""%ROOT_DIR%\Discovery"" && python app.py"

echo.
echo Python services have been started in terminal windows.

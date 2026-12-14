$ErrorActionPreference = "Stop"

$RootDir = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$LogDir = Join-Path $PSScriptRoot "logs"
$MysqlHost = "127.0.0.1"
$MysqlPort = 3306
$MysqldExe = if ($env:UNIFILEHUB_MYSQLD_EXE) { $env:UNIFILEHUB_MYSQLD_EXE } else { "D:\MySQL\bin\mysqld.exe" }
$MysqlIni = if ($env:UNIFILEHUB_MYSQL_INI) { $env:UNIFILEHUB_MYSQL_INI } else { "D:\MySQL\my.ini" }
$ClientExe = if ($env:UNIFILEHUB_CLIENT_EXE) { $env:UNIFILEHUB_CLIENT_EXE } else { "E:\APP\UniFileHub\UniFileHub.exe" }

$Services = @(
    @{ Name = "SharedFile";    Dir = "SharedFile";    Script = "app.py"; Port = 5000;  Protocol = "TCP" }
    @{ Name = "UserInfo";      Dir = "UserInfo";      Script = "app.py"; Port = 5001;  Protocol = "TCP" }
    @{ Name = "FIleHistory";   Dir = "FIleHistory";   Script = "app.py"; Port = 5002;  Protocol = "TCP" }
    @{ Name = "PersonalDrive"; Dir = "PersonalDrive"; Script = "run.py"; Port = 5005;  Protocol = "TCP" }
    @{ Name = "ClipboardSync"; Dir = "ClipboardSync"; Script = "app.py"; Port = 5006;  Protocol = "TCP" }
    @{ Name = "Discovery";     Dir = "Discovery";     Script = "app.py"; Port = 15000; Protocol = "UDP" }
)

function Test-TcpPort($HostName, $Port, $TimeoutMs) {
    $client = New-Object System.Net.Sockets.TcpClient
    try {
        $async = $client.BeginConnect($HostName, $Port, $null, $null)
        if ($async.AsyncWaitHandle.WaitOne($TimeoutMs)) {
            $client.EndConnect($async)
            return $true
        }

        return $false
    } catch {
        return $false
    } finally {
        $client.Close()
    }
}

# Starts mysqld directly as a console process instead of managing the Windows
# service, so no elevation is needed and mysqld is never force-killed by us.
function Start-MysqlConsole {
    if (Test-TcpPort $MysqlHost $MysqlPort 400) {
        Write-Host ("MySQL already listening on {0}:{1}; skipping mysqld start." -f $MysqlHost, $MysqlPort)
        return
    }

    # Leftover mysqld processes (crashed mid-start, or from manual runs) hold
    # locks on the data files and block a fresh start; clean them up first.
    # Run through cmd.exe so taskkill's stderr chatter cannot trip $ErrorActionPreference.
    $stale = Get-Process -Name mysqld -ErrorAction SilentlyContinue
    if ($stale) {
        Write-Host ("Killing {0} stale mysqld process(es) before starting a fresh one..." -f $stale.Count)
        & cmd.exe /c "taskkill /IM mysqld.exe /T /F >nul 2>&1"
        Start-Sleep -Seconds 2
    }

    if (-not (Test-Path $MysqldExe)) {
        throw "mysqld.exe was not found: $MysqldExe. Set UNIFILEHUB_MYSQLD_EXE if MySQL lives elsewhere."
    }

    if (-not (Test-Path $MysqlIni)) {
        throw "my.ini was not found: $MysqlIni. Set UNIFILEHUB_MYSQL_INI if the config lives elsewhere."
    }

    $stdout = Join-Path $LogDir "mysql.console.log"
    $stderr = Join-Path $LogDir "mysql.console.err.log"

    Write-Host ("Starting mysqld directly: {0} --defaults-file={1} --console" -f $MysqldExe, $MysqlIni)
    $process = Start-Process `
        -FilePath $MysqldExe `
        -ArgumentList @("--defaults-file=$MysqlIni", "--console") `
        -WindowStyle Hidden `
        -RedirectStandardOutput $stdout `
        -RedirectStandardError $stderr `
        -PassThru

    $deadline = (Get-Date).AddSeconds(60)
    while ((Get-Date) -lt $deadline -and -not $process.HasExited) {
        if (Test-TcpPort $MysqlHost $MysqlPort 400) {
            Write-Host ("MySQL is ready. PID: {0}" -f $process.Id)
            return
        }

        Start-Sleep -Milliseconds 500
    }

    # mysqld normally becomes ready within seconds; the log tail explains any failure.
    $logTail = ""
    foreach ($logFile in @($stderr, $stdout, "D:\MySQL\Data\mysql.err")) {
        $lines = Get-Content $logFile -Tail 3 -ErrorAction SilentlyContinue
        if ($lines) {
            $logTail = (" Last log lines from {0}: {1}" -f $logFile, (($lines -join " / ") -replace "\s+", " "))
            break
        }
    }

    if ($process.HasExited) {
        throw ("mysqld exited during startup (exit code {0}).{1}" -f $process.ExitCode, $logTail)
    }

    throw ("mysqld did not open {0}:{1} within 60 seconds.{2}" -f $MysqlHost, $MysqlPort, $logTail)
}

function Resolve-PythonExe {
    $python = Get-Command python.exe -ErrorAction SilentlyContinue
    if (-not $python) {
        $python = Get-Command python -ErrorAction SilentlyContinue
    }
    if (-not $python) {
        throw "python.exe was not found in PATH."
    }

    return $python.Source
}

# Launches every service first, then polls all ports together, so one slow
# service no longer delays the startup of the others.
function Start-PythonServices($PythonExe) {
    $launched = @()
    foreach ($service in $Services) {
        $workDir = Join-Path $RootDir $service.Dir
        $scriptPath = Join-Path $workDir $service.Script
        if (-not (Test-Path $scriptPath)) {
            Write-Host ("Skipping {0}: script not found: {1}" -f $service.Name, $scriptPath)
            continue
        }

        $stdout = Join-Path $LogDir ($service.Name + ".out.log")
        $stderr = Join-Path $LogDir ($service.Name + ".err.log")
        $protocol = if ($service.Protocol) { $service.Protocol } else { "TCP" }

        Write-Host ("Starting {0} on {1} port {2}..." -f $service.Name, $protocol, $service.Port)
        try {
            $process = Start-Process `
                -FilePath $PythonExe `
                -ArgumentList @($scriptPath) `
                -WorkingDirectory $workDir `
                -WindowStyle Hidden `
                -RedirectStandardOutput $stdout `
                -RedirectStandardError $stderr `
                -PassThru
        } catch {
            Write-Host ("Failed to launch {0}: {1}" -f $service.Name, $_.Exception.Message)
            continue
        }

        $launched += [pscustomobject]@{
            Name = $service.Name
            Protocol = $protocol
            Port = $service.Port
            ProcessId = $process.Id
            Stdout = $stdout
            Stderr = $stderr
        }
    }

    $pending = @($launched)
    $deadline = (Get-Date).AddSeconds(30)
    while ($pending.Count -gt 0 -and (Get-Date) -lt $deadline) {
        $remaining = @()
        foreach ($item in $pending) {
            if ($item.Protocol -eq "UDP") {
                $isListening = [bool](Get-NetUDPEndpoint -LocalPort $item.Port -ErrorAction SilentlyContinue |
                    Select-Object -First 1)
            } else {
                $isListening = Test-TcpPort "127.0.0.1" $item.Port 400
            }

            if ($isListening) {
                Write-Host ("{0} is listening on {1} port {2}. PID: {3}" -f $item.Name, $item.Protocol, $item.Port, $item.ProcessId)
                continue
            }

            if (-not (Get-Process -Id $item.ProcessId -ErrorAction SilentlyContinue)) {
                Write-Host ("Warning: {0} (PID {1}) exited without opening port {2}. Check {3} and {4}." -f $item.Name, $item.ProcessId, $item.Port, $item.Stdout, $item.Stderr)
                continue
            }

            $remaining += $item
        }

        $pending = $remaining
        if ($pending.Count -gt 0) {
            Start-Sleep -Milliseconds 400
        }
    }

    foreach ($item in $pending) {
        Write-Host ("Warning: {0} did not open {1} port {2} within 30 seconds. Check {3} and {4}." -f $item.Name, $item.Protocol, $item.Port, $item.Stdout, $item.Stderr)
    }
}

function Start-UniFileHubClient {
    if (-not $ClientExe) {
        return
    }

    if (-not (Test-Path $ClientExe)) {
        Write-Host ("Warning: UniFileHub client executable not found: {0}" -f $ClientExe)
        return
    }

    $clientFullPath = (Resolve-Path $ClientExe).Path
    $clientName = [System.IO.Path]::GetFileName($clientFullPath)

    $existing = Get-CimInstance Win32_Process -Filter ("Name='{0}'" -f $clientName.Replace("'", "''")) -ErrorAction SilentlyContinue |
        Where-Object { $_.ExecutablePath -and $_.ExecutablePath -ieq $clientFullPath } |
        Select-Object -First 1

    if ($existing) {
        Write-Host ("UniFileHub client is already running. PID: {0}" -f $existing.ProcessId)
        return
    }

    Write-Host ("Starting UniFileHub client: {0}" -f $clientFullPath)
    Start-Process -FilePath $clientFullPath -WorkingDirectory (Split-Path $clientFullPath -Parent) | Out-Null
}

New-Item -ItemType Directory -Force -Path $LogDir | Out-Null

Start-MysqlConsole

Write-Host "Cleaning stale UniFileHub services..."
& (Join-Path $PSScriptRoot "win_stop_all_silent.ps1") -SkipMysql -Quiet

$pythonExe = Resolve-PythonExe

Write-Host "Starting Python services..."
Start-PythonServices $pythonExe

Start-UniFileHubClient

Write-Host ""
Write-Host ("All available services have been started. Logs: {0}" -f $LogDir)

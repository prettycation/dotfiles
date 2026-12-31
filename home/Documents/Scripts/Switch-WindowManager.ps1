# The login script passes -Manager if chezmoi finds leopardwm.exe at render time.
# Without -Manager, keep the running manager or use Get-LoginManager to select one.
[CmdletBinding()]
param(
    [ValidateSet('GlazeWM', 'Wiri', 'LeopardWM')]
    [string]$Manager
)

$ErrorActionPreference = 'Stop'
$session = (Get-Process -Id $PID).SessionId
$leopardConfig = Join-Path ([Environment]::GetFolderPath('ApplicationData')) 'leopardwm\config'
$shortcuts = Join-Path $leopardConfig 'shortcuts.ahk'
$ahk = Join-Path $env:ProgramFiles 'AutoHotkey\v2\AutoHotkey64.exe'
$dataFolder = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'YASB\data\ashbornxs.yasbelestia\FrameWelcome'
$settings = Join-Path $dataFolder 'settings.json'
$lastChoice = Join-Path $dataFolder 'last-window-manager.txt'
# Only an immediate rollback may restore this layout. Later switches can have new windows.
$snapshot = "glazelia-rollback-$session"

function Get-RunningManager {
    $names = Get-Process -Name glazewm,wiri,leopardwm -ErrorAction SilentlyContinue |
        Where-Object {
            # GlazeWM names the CLI and the daemon alike. Keep elevated processes
            # with an unreadable path, but skip transient clients and Scoop shims.
            $_.SessionId -eq $session -and $_.Path -notmatch '[\\/](?:shims[\\/](?:glazewm|wiri|leopardwm)|cli[\\/]glazewm)\.exe$'
        } | Select-Object -ExpandProperty ProcessName -Unique
    if (@($names).Count -gt 1) { throw "Multiple window managers are running: $names" }
    return $names
}

function Get-ManagerProgram([string]$Name) {
    $path = (Get-Command "$Name.exe" -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
    # Launch the real executable so a waiting Scoop shim cannot look like a second daemon.
    $shim = [IO.Path]::ChangeExtension($path, '.shim')
    if ((Test-Path -LiteralPath $shim) -and (Get-Content -LiteralPath $shim -Raw) -match '(?m)^path\s*=\s*"([^"]+)"') {
        $path = $Matches[1]
    }
    return (Get-Item -LiteralPath $path).FullName
}

function Assert-ManagerReady([string]$Name) {
    $null = Get-ManagerProgram $Name
    if ($Name -eq 'Wiri') { $null = Get-ManagerProgram 'wiri-ctl' }
    if ($Name -eq 'LeopardWM') {
        $null = Get-ManagerProgram 'lwm'
        # Check the actual file through the Scoop junction, including hidden files.
        $config = Join-Path $leopardConfig 'config.toml'
        for ($attempt = 1; ; $attempt++) {
            try {
                $null = Get-Content -LiteralPath $config -TotalCount 1 -Force -ErrorAction Stop
                break
            } catch {
                if ($attempt -ge 3) { throw "Cannot read LeopardWM config '$config': $($_.Exception.Message)" }
                Start-Sleep -Milliseconds 150
            }
        }
        if (Test-Path -LiteralPath $shortcuts) {
            $null = Get-Item -LiteralPath $ahk
            & $ahk /ErrorStdOut /Validate $shortcuts | Out-Null
            if ($LASTEXITCODE -ne 0) { throw "Invalid shortcut file: $shortcuts" }
        }
    }
}

function Get-LoginManager {
    $saved = 'auto'
    if (Test-Path -LiteralPath $settings) {
        try {
            $saved = (Get-Content -LiteralPath $settings -Raw -Encoding UTF8 | ConvertFrom-Json).windowManager
        } catch { Write-Warning "Cannot read Glazelia settings. $_" }
    }
    $order = 'GlazeWM', 'Wiri', 'LeopardWM'
    if ($saved -notin $order -and (Test-Path -LiteralPath $lastChoice)) {
        try { $saved = (Get-Content -LiteralPath $lastChoice -Raw -Encoding UTF8).Trim() }
        catch { Write-Warning "Cannot read the last window manager. $_" }
    }
    if ($saved -in $order) {
        try { Assert-ManagerReady $saved; return $saved }
        catch { Write-Warning "Saved manager unavailable. Using automatic selection. $_" }
    }
    foreach ($candidate in $order) {
        if ($candidate -eq $saved) { continue }
        try { Assert-ManagerReady $candidate } catch { continue }
        return $candidate
    }
    throw 'No configured window manager is available.'
}

function Save-ManagerChoice([string]$Name) {
    # FrameWelcome owns settings.json and may save it while a switch is in flight.
    # A storage error must not roll back a working desktop.
    try {
        if (!(Test-Path -LiteralPath $dataFolder -PathType Container)) {
            $null = New-Item -ItemType Directory -Path $dataFolder -Force
        }
        Set-Content -LiteralPath $lastChoice -Value $Name -Encoding ASCII -NoNewline
    } catch { Write-Warning "Switched to $Name but could not save the login choice. $_" }
}

function Start-LeopardShortcuts {
    # #SingleInstance Ignore makes repeated requests safe.
    if (Test-Path -LiteralPath $shortcuts) {
        Start-Process -FilePath $ahk -WindowStyle Hidden -ArgumentList ('"' + $shortcuts + '"')
    }
}

function Initialize-WiriSnapshotDirectory {
    # Wiri 0.3.1 cannot create its first snapshots folder through a Scoop
    # junction (Windows error 183). Create it at the junction's target first.
    $root = Join-Path $env:APPDATA 'wiri'
    if (Test-Path -LiteralPath (Join-Path $root 'snapshots') -PathType Container) { return }
    if (Test-Path -LiteralPath $root -PathType Container) {
        $folder = Get-Item -LiteralPath $root -Force
        if ($folder.LinkType -eq 'Junction' -and $folder.Target) {
            # Windows PowerShell 5.1 can expose Target as an array.
            $root = @($folder.Target)[0]
        }
    }
    $null = New-Item -ItemType Directory -Path (Join-Path $root 'snapshots') -Force
}

function Invoke-GlazeClient([ValidateSet('command wm-exit', 'query paused')][string]$Arguments) {
    # A wedged IPC server can accept a connection without ever replying. Bound
    # the client itself, before the separate daemon-exit/readiness checks.
    $client = [Diagnostics.Process]::new()
    try {
        $client.StartInfo.FileName = Get-ManagerProgram 'GlazeWM'
        $client.StartInfo.Arguments = $Arguments
        $client.StartInfo.UseShellExecute = $false
        $client.StartInfo.CreateNoWindow = $true
        $client.StartInfo.RedirectStandardOutput = $true
        $client.StartInfo.RedirectStandardError = $true
        $null = $client.Start()
        $output = $client.StandardOutput.ReadToEndAsync()
        $errors = $client.StandardError.ReadToEndAsync()
        if (!$client.WaitForExit(4000)) {
            # Only reap the short-lived client we started, never the desktop.
            try { $client.Kill() } catch [InvalidOperationException] {}
            throw "GlazeWM IPC timed out after 4s ($Arguments)."
        }
        if (!$output.Wait(500) -or !$errors.Wait(500)) { throw "GlazeWM IPC output timed out ($Arguments)." }
        if ($client.ExitCode -ne 0) {
            throw "GlazeWM $Arguments failed (exit $($client.ExitCode)): $($errors.Result.Trim())"
        }
        return $output.Result
    } finally {
        $client.Dispose()
    }
}

function Stop-DesktopManager([string]$Name, [switch]$SkipSnapshot) {
    $exitError = $null
    switch ($Name) {
        'Wiri' {
            if (!$SkipSnapshot) {
                Initialize-WiriSnapshotDirectory
                & wiri-ctl.exe save-snapshot $snapshot | Out-Null
                if ($LASTEXITCODE -ne 0) { throw 'Wiri snapshot failed. Leaving Wiri running.' }
            }
            & wiri-ctl.exe quit | Out-Null
        }
        'GlazeWM' {
            try { Invoke-GlazeClient 'command wm-exit' | Out-Null }
            catch {
                # IPC can close before the daemon finishes shutting down.
                # Report the client error only if the daemon outlives the wait.
                $exitError = $_.Exception.Message
            }
        }
        'LeopardWM' { & lwm.exe stop | Out-Null }
    }
    $until = [DateTime]::UtcNow.AddSeconds(15)
    do {
        if (!(Get-RunningManager)) { return }
        Start-Sleep -Milliseconds 200
    } while ([DateTime]::UtcNow -lt $until)
    # The daemon can exit during the final sleep, just before the deadline.
    if (!(Get-RunningManager)) { return }
    if ($exitError) { throw "$exitError No other manager was started." }
    throw "$Name did not exit. No other manager was started."
}

function Test-ManagerConnection([string]$Name) {
    # Windows PowerShell can turn native stderr into a terminating error
    # while the daemon is still opening its IPC endpoint.
    try {
        switch ($Name) {
            'Wiri' { & wiri-ctl.exe version --timeout 1 2>$null | Out-Null }
            'GlazeWM' {
                $reply = Invoke-GlazeClient 'query paused'
                return ($reply | ConvertFrom-Json).success -eq $true
            }
            'LeopardWM' { & lwm.exe status 2>$null | Out-Null }
        }
        return ($LASTEXITCODE -eq 0)
    } catch {
        return $false
    }
}

function Wait-ManagerConnection([string]$Name) {
    $until = [DateTime]::UtcNow.AddSeconds(12)
    do {
        Start-Sleep -Milliseconds 250
        if ((Get-RunningManager) -eq $Name -and (Test-ManagerConnection $Name)) {
            if ($Name -eq 'LeopardWM') { Start-LeopardShortcuts }
            return
        }
    } while ([DateTime]::UtcNow -lt $until)
    throw "$Name did not become ready."
}

function Start-DesktopManager([string]$Name, [switch]$Rollback) {
    if (Get-RunningManager) { throw 'A window manager is already running.' }
    $launch = @{ FilePath = Get-ManagerProgram $Name; WindowStyle = 'Hidden' }
    switch ($Name) {
        'Wiri' { $launch.ArgumentList = '--no-autostart' }
        'GlazeWM' { $launch.ArgumentList = 'start' }
    }
    Start-Process @launch
    Wait-ManagerConnection $Name
    if ($Name -eq 'Wiri' -and $Rollback) {
        & wiri-ctl.exe load-snapshot $snapshot | Out-Null
        if ($LASTEXITCODE -ne 0) { Write-Warning 'Wiri started but could not restore the layout.' }
    }
}

$mutex = [Threading.Mutex]::new($false, 'Local\Glazelia.WindowManager.Switch')
$locked = $false
try {
    try { $locked = $mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $locked = $true }
    if (!$locked) { throw 'A window manager switch is already in progress.' }
    $previous = Get-RunningManager
    $explicit = [bool]$Manager
    if (!$explicit) {
        $Manager = if ($previous) { $previous } else { Get-LoginManager }
    }
    if ($previous -eq $Manager) {
        Wait-ManagerConnection $Manager
    } else {
        if ($explicit) { Assert-ManagerReady $Manager }
        if ($previous) {
            Assert-ManagerReady $previous
            Stop-DesktopManager $previous
        }
        try {
            Start-DesktopManager $Manager
        } catch {
            $failure = $_
            if ((Get-RunningManager) -eq $Manager) { Stop-DesktopManager $Manager -SkipSnapshot }
            if ($previous -and !(Get-RunningManager)) { Start-DesktopManager $previous -Rollback }
            throw $failure
        }
    }
    if ($explicit) { Save-ManagerChoice $Manager }
} catch {
    # YASB logs only the first line of stderr, which can otherwise be a line number.
    [Console]::Error.WriteLine($_.Exception.Message)
    throw
} finally {
    if ($locked) { $mutex.ReleaseMutex() }
    $mutex.Dispose()
}

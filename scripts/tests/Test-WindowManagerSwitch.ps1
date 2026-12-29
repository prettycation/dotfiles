# Run with pwsh -NoProfile -File scripts/tests/Test-WindowManagerSwitch.ps1.
# Parse the real script, but execute only a copy with all external effects replaced.
$ErrorActionPreference = 'Stop'
$path = Join-Path $PSScriptRoot '../../home/Documents/Scripts/Switch-WindowManager.ps1'
$errors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$null, [ref]$errors)
if ($errors) { throw ($errors -join "`n") }
$body = $ast.Extent.Text
$commands = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true)
$pure = 'Join-Path','Where-Object','Select-Object','ConvertFrom-Json','Write-Warning','Out-Null',
    'Get-RunningManager','Get-ManagerProgram','Assert-ManagerReady','Get-LoginManager','Save-ManagerChoice','Start-LeopardShortcuts','Initialize-WiriSnapshotDirectory',
    'Invoke-GlazeClient','Stop-DesktopManager','Test-ManagerConnection','Wait-ManagerConnection','Start-DesktopManager'
foreach ($call in ($commands | Sort-Object { $_.Extent.StartOffset } -Descending)) {
    $token = $call.CommandElements[0].Extent
    $name = $token.Text
    if ($name -in $pure) { continue }
    $mock = switch ($name) {
        { $_ -in 'Get-Process','Get-Command','Get-Item','Get-Content','Set-Content','Test-Path','New-Item','Start-Process','Start-Sleep' } { "Mock-$name" }
        { $_ -in 'wiri-ctl.exe','glazewm.exe','lwm.exe','$ahk' } { "Invoke-FakeCli '$name'" }
        default { throw "Unmocked command: $name" }
    }
    $body = $body.Remove($token.StartOffset, $name.Length).Insert($token.StartOffset, $mock)
}
$body = $body.Replace('Local\Glazelia.WindowManager.Switch', "Local\Test-Switch-$PID")
$body = $body.Replace('$env:APPDATA', "'C:\Mock\Roaming'")
$body = $body.Replace("[Environment]::GetFolderPath('ApplicationData')", "'C:\Mock\Roaming'")
$body = $body.Replace("[Environment]::GetFolderPath('LocalApplicationData')", "'C:\Mock\Local'")
$body = $body.Replace('[Console]::Error.WriteLine($_.Exception.Message)', '$state.diagnostic = $_.Exception.Message')
$body = $body.Replace('[Diagnostics.Process]::new()', '(New-FakeGlazeClient)')
if ($body -notmatch 'New-FakeGlazeClient' -or $body -match '\[Diagnostics\.Process\]::') { throw 'Unmocked GlazeWM client' }
# Allow two attempts per launch without waiting on a real clock.
$body = $body.Replace('[DateTime]::UtcNow -lt $until', '$state.attempts -lt 2')
$simulate = [scriptblock]::Create($body)

function Mock-Get-Process($Id, $Name, $ErrorAction) {
    if ($Id) { return @{SessionId = 1} }
    foreach ($wm in $state.running) {
        [pscustomobject]@{SessionId = 1; ProcessName = $wm; Path = "C:\Apps\$wm.exe"}
    }
    [pscustomobject]@{SessionId = 1; ProcessName = 'glazewm'; Path = 'C:\Apps\cli\GlazeWM.exe'}
    [pscustomobject]@{SessionId = 1; ProcessName = 'wiri'; Path = 'C:\Scoop\shims\wiri.exe'}
    [pscustomobject]@{SessionId = 2; ProcessName = 'wiri'; Path = $null}
}
function Mock-Get-Command($Name, $CommandType, $ErrorAction) {
    if ($Name -in $state.missing) { throw "Missing $Name" }
    [pscustomobject]@{Source = "C:\Apps\$Name"}
}
function Mock-Get-Item($LiteralPath, [switch]$Force) {
    if ((Split-Path $LiteralPath -Leaf) -in $state.missing) { throw "Missing $LiteralPath" }
    if ($LiteralPath -eq 'C:\Mock\Roaming\wiri' -and $state.target) {
        return @{LinkType = 'Junction'; Target = $state.target}
    }
    @{FullName = $LiteralPath}
}
function Mock-Test-Path($LiteralPath, $PathType) {
    if ($LiteralPath -eq 'C:\Mock\Roaming\wiri\snapshots') { return !$state.needsDirectory }
    if ($LiteralPath -like '*\last-window-manager.txt') { return $null -ne $state.history }
    if ($LiteralPath -like '*\settings.json') { return !$state.noSettings }
    if ($LiteralPath -like '*\FrameWelcome') { return !$state.noFolder }
    $LiteralPath -notlike '*.shim'
}
function Mock-New-Item($Path, $ItemType, [switch]$Force) {
    if ($ItemType -ne 'Directory' -or !$Force) { throw "Unexpected creation: $Path" }
    $state.calls += "mkdir $Path"
    if ($Path -like '*\FrameWelcome') { $state.noFolder = $false; return }
    if ($state.denyDirectory) { throw 'Cannot create snapshots' }
    $state.needsDirectory = $false
}
function Mock-Get-Content($LiteralPath, [switch]$Raw, $Encoding, $TotalCount, [switch]$Force, $ErrorAction) {
    if ($LiteralPath -eq 'C:\Mock\Roaming\leopardwm\config\config.toml') {
        if (!$Force -or $TotalCount -ne 1) { throw 'Expected a forced readability check' }
        $state.configReads++
        if ('config.toml' -in $state.missing -or $state.configReads -le $state.failReads) { throw "Missing $LiteralPath" }
        return '[layout]'
    }
    if ($LiteralPath -like '*\last-window-manager.txt') { return $state.history }
    if ($LiteralPath -notlike '*settings.json') { throw "Unexpected read $LiteralPath" }
    @{windowManager = $state.saved} | ConvertTo-Json
}
function Mock-Set-Content($LiteralPath, $Value, $Encoding, [switch]$NoNewline) {
    if ($LiteralPath -ne 'C:\Mock\Local\YASB\data\ashbornxs.yasbelestia\FrameWelcome\last-window-manager.txt') {
        throw "Unexpected write $LiteralPath"
    }
    if ($state.denyHistory -or $state.noFolder) { throw 'Cannot save history' }
    $state.history = $Value
    $state.writes++
}
function Mock-Start-Sleep($Milliseconds) {
    if ($Milliseconds -in 200,250) { $state.attempts++ }
    if ($Milliseconds -eq 200 -and $state.attempts -eq $state.delayedExit) { $state.running = @() }
}
function Mock-Start-Process($FilePath, $ArgumentList, $WindowStyle) {
    $name = [IO.Path]::GetFileNameWithoutExtension($FilePath)
    if ($name -eq 'AutoHotkey64') { $state.helper++; return }
    if ($state.running) { throw 'Overlapping managers' }
    if ($name -eq $state.failLaunch) { throw "Start failed: $name" }
    $state.calls += "start $name"
    $state.attempts = 0
    $state.running = @($name)
}
function New-FakeGlazeClient {
    $client = [pscustomobject]@{
        StartInfo = [Diagnostics.ProcessStartInfo]::new()
        StandardOutput = $null
        StandardError = $null
        ExitCode = 0
    }
    $client | Add-Member ScriptMethod Start {
        if ($this.StartInfo.FileName -ne 'C:\Apps\GlazeWM.exe') { throw 'Wrong GlazeWM executable' }
        $parts = $this.StartInfo.Arguments.Split(' ')
        $reply = Invoke-FakeCli 'glazewm.exe' @parts
        $this.ExitCode = $LASTEXITCODE
        $this.StandardOutput = [IO.StringReader]::new("$reply")
        $this.StandardError = [IO.StringReader]::new('no IPC reply')
    }
    $client | Add-Member ScriptMethod WaitForExit {
        param($milliseconds)
        if ($milliseconds -le 0 -or $milliseconds -gt 5000) { throw 'Unbounded wait' }
        return $this.StartInfo.Arguments -ne $state.hang
    }
    $client | Add-Member ScriptMethod Kill { $state.calls += "cancel $($this.StartInfo.Arguments)" }
    $client | Add-Member ScriptMethod Dispose {}
    return $client
}
function Invoke-FakeCli($program) {
    $code = 0
    switch ($args[0]) {
        '/ErrorStdOut' { if ($state.invalid) { $code = 1 } }
        'save-snapshot' { $state.calls += 'save'; if ($state.noSave -or $state.needsDirectory) { $code = 1 } }
        'load-snapshot' { $state.calls += 'restore' }
        { $_ -in 'command','stop','quit' } {
            $state.calls += "stop $($state.running)"
            if ($_ -eq 'command' -and $state.exitError) { $code = 1 }
            if (!$state.stuck -and !$state.delayedExit) { $state.running = @() }
        }
        { $_ -in 'query','version','status' } {
            if ($state.coldStart -and $state.attempts -eq 1) { throw 'IPC not ready' }
            if ($state.running -contains $state.timeout) { $code = 1 }
            if ($_ -eq 'query') { '{"success":true,"data":false}' }
        }
        default { throw "Unexpected $program $args" }
    }
    Set-Variable -Scope 1 -Name LASTEXITCODE -Value $code
}

function Test-Switch($Title, $From, $To, $Expected, $Options = @{}, $Failure = '', $Helper = 0) {
    $state = @{running = @($From); calls = @(); helper = 0; saved = 'auto'; attempts = 0; writes = 0; configReads = 0}
    foreach ($key in $Options.Keys) { $state[$key] = $Options[$key] }
    $parameters = @{}
    if ($To) { $parameters.Manager = $To }
    $message = ''
    try { & $simulate @parameters } catch { $message = $_.Exception.Message }
    $actual = $state.calls -join ','
    if ($Failure -and $state.diagnostic -ne $message) { throw "$Title missing diagnostic for YASB" }
    $shouldSave = $To -and !$Failure -and !$state.denyHistory
    if ($state.writes -ne [int]$shouldSave -or ($shouldSave -and $state.history -ne $To) -or
        (!$shouldSave -and $state.history -ne $Options.history)) {
        throw "$Title unexpected history '$($state.history)' after $($state.writes) writes"
    }
    if ($actual -ne $Expected -or $state.helper -ne $Helper -or
        ($Failure -and $message -notlike "*$Failure*") -or (!$Failure -and $message)) {
        throw "$Title expected '$Expected' + '$Failure', got '$actual' + '$message', helper $($state.helper)"
    }
    "PASS $Title"
}

$names = 'GlazeWM','Wiri','LeopardWM'
foreach ($from in $names) {
    Test-Switch "Unresponsive existing $from stays untouched" $from $from '' @{timeout=$from} 'did not become ready'
    Test-Switch "Retry $from after IPC exception" @() $from "start $from" @{coldStart=$true} -Helper ([int]($from -eq 'LeopardWM'))
    foreach ($to in $names) {
        $events = if ($to -eq $from) { '' } elseif ($from -eq 'Wiri') { "save,stop Wiri,start $to" } else { "stop $from,start $to" }
        Test-Switch "$from to $to" $from $to $events -Helper ([int]($to -eq 'LeopardWM'))
    }
}
Test-Switch 'Login keeps running manager' 'Wiri' '' '' @{saved='glazewm'}
Test-Switch 'Login starts missing helper' 'LeopardWM' '' '' -Helper 1
Test-Switch 'Login follows manual choice' @() '' 'start leopardwm' @{saved='leopardwm'} -Helper 1
Test-Switch 'Auto resumes Leopard' @() '' 'start LeopardWM' @{history='LeopardWM'} -Helper 1
Test-Switch 'Manual setting takes precedence over history' @() '' 'start wiri' @{saved='wiri';history='LeopardWM'}
Test-Switch 'Running desktop takes precedence over history' 'GlazeWM' '' '' @{history='LeopardWM'}
Test-Switch 'History works before first settings save' @() '' 'start Wiri' @{history='Wiri';noSettings=$true}
Test-Switch 'First switch creates history folder' @() 'GlazeWM' 'start GlazeWM,mkdir C:\Mock\Local\YASB\data\ashbornxs.yasbelestia\FrameWelcome' @{noSettings=$true;noFolder=$true}
Test-Switch 'Ignore invalid history' @() '' 'start GlazeWM' @{history='unknown.exe'}
Test-Switch 'Fallback does not replace history' @() '' 'start GlazeWM' @{history='LeopardWM';missing='config.toml'}
Test-Switch 'Temporary config read failure' 'GlazeWM' 'LeopardWM' 'stop GlazeWM,start LeopardWM' @{failReads=2} -Helper 1
Test-Switch 'Permanent read failure reports path before stopping' 'GlazeWM' 'LeopardWM' '' @{history='Wiri';missing='config.toml'} 'C:\Mock\Roaming\leopardwm\config\config.toml'
Test-Switch 'History write failure keeps new desktop' 'GlazeWM' 'LeopardWM' 'stop GlazeWM,start LeopardWM' @{denyHistory=$true;history='GlazeWM'} -Helper 1
Test-Switch 'Login without saved executable' @() '' 'start GlazeWM' @{saved='wiri';missing='wiri.exe'}
Test-Switch 'Login without saved config' @() '' 'start Wiri' @{saved='leopardwm';missing='glazewm.exe','config.toml'}
Test-Switch 'Explicit unavailable target never falls back' @() 'Wiri' '' @{missing='wiri.exe'} 'Missing'
Test-Switch 'Automatic priority' @() '' 'start GlazeWM'
Test-Switch 'Automatic fallback to Wiri' @() '' 'start Wiri' @{missing='glazewm.exe'}
Test-Switch 'Automatic fallback to Leopard' @() '' 'start LeopardWM' @{missing='glazewm.exe','wiri-ctl.exe'} -Helper 1
Test-Switch 'Reject multiple managers' @('GlazeWM','Wiri') 'LeopardWM' '' @{} 'Multiple'
Test-Switch 'Missing config before stop' 'Wiri' 'LeopardWM' '' @{missing='config.toml'} 'Missing'
Test-Switch 'Invalid AHK before stop' 'Wiri' 'LeopardWM' '' @{invalid=$true} 'Invalid shortcut'
Test-Switch 'First snapshot in ordinary folder' 'Wiri' 'GlazeWM' 'mkdir C:\Mock\Roaming\wiri\snapshots,save,stop Wiri,start GlazeWM' @{needsDirectory=$true}
Test-Switch 'First snapshot through Scoop junction' 'Wiri' 'GlazeWM' 'mkdir C:\Mock\Persist\wiri\snapshots,save,stop Wiri,start GlazeWM' @{needsDirectory=$true;target='C:\Mock\Persist\wiri'}
Test-Switch 'Windows PowerShell junction target array' 'Wiri' 'GlazeWM' 'mkdir C:\Mock\Persist\wiri\snapshots,save,stop Wiri,start GlazeWM' @{needsDirectory=$true;target=@('C:\Mock\Persist\wiri')}
Test-Switch 'Existing snapshot directory is reused' 'Wiri' 'GlazeWM' 'save,stop Wiri,start GlazeWM' @{target='C:\Mock\Persist\wiri'}
Test-Switch 'Cannot create snapshots keeps Wiri' 'Wiri' 'GlazeWM' 'mkdir C:\Mock\Roaming\wiri\snapshots' @{needsDirectory=$true;denyDirectory=$true} 'Cannot create snapshots'
Test-Switch 'Failed snapshot keeps Wiri' 'Wiri' 'GlazeWM' 'save' @{noSave=$true} 'snapshot failed'
Test-Switch 'Stop timeout blocks start' 'GlazeWM' 'Wiri' 'stop GlazeWM' @{stuck=$true} 'did not exit'
Test-Switch 'Hung exit cancels only its client' 'GlazeWM' 'Wiri' 'stop GlazeWM,cancel command wm-exit' @{stuck=$true;hang='command wm-exit';history='GlazeWM'} 'IPC timed out'
Test-Switch 'Hung query has a bounded retry' 'GlazeWM' 'GlazeWM' 'cancel query paused,cancel query paused' @{hang='query paused';history='Wiri'} 'did not become ready'
Test-Switch 'Failed exit reports stderr without launching' 'GlazeWM' 'Wiri' 'stop GlazeWM' @{exitError=$true;stuck=$true} 'no IPC reply'
Test-Switch 'Exit closed IPC after daemon stopped' 'GlazeWM' 'Wiri' 'stop GlazeWM,start Wiri' @{exitError=$true}
Test-Switch 'IPC closes before GlazeWM exits' 'GlazeWM' 'LeopardWM' 'stop GlazeWM,start LeopardWM' @{exitError=$true;delayedExit=1} -Helper 1
Test-Switch 'GlazeWM exits after client timeout' 'GlazeWM' 'Wiri' 'stop GlazeWM,cancel command wm-exit,start Wiri' @{hang='command wm-exit';delayedExit=1}
Test-Switch 'GlazeWM exits during the final wait' 'GlazeWM' 'LeopardWM' 'stop GlazeWM,start LeopardWM' @{exitError=$true;delayedExit=2} -Helper 1
Test-Switch 'Launch failure restores Wiri' 'Wiri' 'LeopardWM' 'save,stop Wiri,start Wiri,restore' @{failLaunch='LeopardWM'} 'Start failed'
Test-Switch 'IPC timeout avoids saving broken Wiri' 'GlazeWM' 'Wiri' 'stop GlazeWM,start Wiri,stop Wiri,start GlazeWM' @{timeout='Wiri'} 'did not become ready'
Test-Switch 'IPC timeout restores helper' 'LeopardWM' 'GlazeWM' 'stop LeopardWM,start GlazeWM,stop GlazeWM,start LeopardWM' @{timeout='GlazeWM'} 'did not become ready' 1

# Exercise several independent invocations with only the on-disk choice shared.
$state = @{saved='auto';running=@('GlazeWM');calls=@();attempts=0;helper=0;writes=0;configReads=0}
& $simulate -Manager Wiri
if ($state.history -ne 'Wiri') { throw 'First switch was not saved' }
& $simulate -Manager LeopardWM
$state.timeout = 'GlazeWM'
try { & $simulate -Manager GlazeWM } catch { if ($_.Exception.Message -notlike '*did not become ready*') { throw } }
if ($state.history -ne 'LeopardWM' -or $state.writes -ne 2 -or $state.running[0] -ne 'LeopardWM') {
    throw 'Failed switch changed history or did not roll back'
}
$state = @{saved='auto';running=@();calls=@();attempts=0;helper=0;writes=0;configReads=0;history=$state.history}
& $simulate
if (($state.calls -join ',') -ne 'start LeopardWM' -or $state.helper -ne 1 -or $state.writes -ne 0) {
    throw 'Fresh login did not restore the last successful selection'
}
'PASS Consecutive switches, IPC failure with rollback and new login'

$serviceGroups = @{
    FaxService = @('Fax')
    HomeGroup = @('HomeGroupListener','HomeGroupProvider')
    InsiderService = @('wisvc')
    NvidiaTelemetry = @('NvTelemetryContainer')
}

function Get-ManagedServiceState($Name) {
    $svc = Get-CimInstance -ClassName Win32_Service -Filter "Name='$Name'" -ErrorAction Stop
    if (!$svc) { return }
    if ($svc.State -notin 'Running','Stopped') { throw "Service $Name is $($svc.State)" }
    $mode = switch ($svc.StartMode) {
        Auto { if ($svc.DelayedAutoStart) { 'delayed-auto' } else { 'auto' } }
        Manual { 'demand' }
        Disabled { 'disabled' }
        default { throw "Unsupported startup mode for $Name" }
    }
    if ($mode -eq 'disabled' -and $svc.State -eq 'Running') {
        throw "Wait for disabled service $Name to stop before retrying"
    }
    [pscustomobject]@{ Name = $Name; Mode = $mode; Running = ($svc.State -eq 'Running') }
}

function Set-ManagedServiceState($State) {
    $name = $State.Name
    $current = Get-ManagedServiceState $name
    if (!$current) { throw "Missing service $name" }
    if ($current.Running -and !$State.Running) { Stop-Service -Name $name -ErrorAction Stop }
    if ($current.Mode -ne $State.Mode) {
        & "$env:SystemRoot\System32\sc.exe" config $name start= $State.Mode | Out-Null
        if ($LASTEXITCODE) { throw "Cannot configure $name ($LASTEXITCODE)" }
    }
    if ($State.Running -and !$current.Running) { Start-Service -Name $name -ErrorAction Stop }
    $actual = Get-ManagedServiceState $name
    if (!$actual -or $actual.Mode -ne $State.Mode -or $actual.Running -ne $State.Running) {
        throw "Service readback failed for $name"
    }
}

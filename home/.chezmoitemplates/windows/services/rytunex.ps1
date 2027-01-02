$serviceGroups = @{
    VisualStudioTelemetry = @('VSStandardCollectorService150')
    ErrorReporting = @('WerSvc','wercplsupport')
    TelemetryServices = @('DiagTrack','diagnosticshub.standardcollector.service')
    SysMain = @('SysMain')
    PrintService = @('Spooler')
    SensorServices = @('SensrSvc','SensorService')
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
    if ($Name -ne 'VSStandardCollectorService150' -and $mode -eq 'disabled' -and $svc.State -eq 'Running') {
        throw "Wait for disabled service $Name to stop before retrying"
    }
    [pscustomobject]@{ Name = $Name; Mode = $mode; Running = ($svc.State -eq 'Running') }
}

function Set-ManagedServiceState($State) {
    $name = $State.Name
    $current = Get-ManagedServiceState $name
    if (!$current) { throw "Missing service $name" }
    $modeOnly = $name -eq 'VSStandardCollectorService150'
    if (!$modeOnly -and $current.Running -and !$State.Running) { Stop-Service -Name $name -ErrorAction Stop }
    if ($current.Mode -ne $State.Mode) {
        & "$env:SystemRoot\System32\sc.exe" config $name start= $State.Mode | Out-Null
        if ($LASTEXITCODE) { throw "Cannot configure $name ($LASTEXITCODE)" }
    }
    if (!$modeOnly -and $State.Running -and !$current.Running) { Start-Service -Name $name -ErrorAction Stop }
    $actual = Get-ManagedServiceState $name
    if (!$actual -or $actual.Mode -ne $State.Mode -or (!$modeOnly -and $actual.Running -ne $State.Running)) {
        throw "Service readback failed for $name"
    }
}

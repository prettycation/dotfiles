$taskGroups = @{
    NvidiaTelemetry = @(
        '\NvTmRepOnLogon_{B2FE1952-0186-46C3-BAEC-A80AA35AC5B8}'
        '\NvTmRep_{B2FE1952-0186-46C3-BAEC-A80AA35AC5B8}'
        '\NvTmMon_{B2FE1952-0186-46C3-BAEC-A80AA35AC5B8}'
    )
    FirefoxTelemetry = @(
        '\Mozilla\Firefox Default Browser Agent 308046B0AF4A39CB'
        '\Mozilla\Firefox Default Browser Agent D2CEEC440E2074BD'
    )
}

function Get-ManagedTask($Path) {
    $scheduler = New-Object -ComObject Schedule.Service
    $scheduler.Connect()
    try {
        $folder = $scheduler.GetFolder([IO.Path]::GetDirectoryName($Path))
        $folder.GetTask([IO.Path]::GetFileName($Path))
    } catch {
        # File or folder absent. Never treat access denied as absence.
        if ($_.Exception.GetBaseException().HResult -notin -2147024894,-2147024893) { throw }
    }
}

function Set-ManagedTaskEnabled($Path, [bool]$Enabled) {
    $task = Get-ManagedTask $Path
    if (!$task) { throw "Missing task $Path" }
    if ($task.Enabled -eq $Enabled) { return }
    $task.Enabled = $Enabled
    $actual = Get-ManagedTask $Path
    if (!$actual -or $actual.Enabled -ne $Enabled) { throw "Task readback failed for $Path" }
}

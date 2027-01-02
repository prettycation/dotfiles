# Machine-wide first snapshots. The backup never supplies target names.
$backupKey = 'SOFTWARE\Chezmoi\RyTuneX\OriginalState'

function Get-OriginalState($Id) {
    $json = [Microsoft.Win32.Registry]::GetValue("HKEY_LOCAL_MACHINE\$backupKey", $Id, $null)
    if ($null -eq $json) { return }
    if ($json -isnot [string] -or !$json.TrimStart().StartsWith('{')) { throw "Invalid backup for $Id" }
    ConvertFrom-Json -InputObject $json -ErrorAction Stop
}

function Save-OriginalState($Id, $State) {
    $key = [Microsoft.Win32.Registry]::LocalMachine.CreateSubKey($backupKey)
    try {
        if ($null -eq $key.GetValue($Id)) {
            $json = ConvertTo-Json $State -Compress
            $key.SetValue($Id, $json)
            if ($key.GetValue($Id) -cne $json) { throw "Backup failed for $Id" }
        }
    } finally { $key.Dispose() }
}

function Get-MaintenancePlan($Groups, [switch]$Restore) {
    foreach ($kind in 'Service','Task') {
        $catalog = if ($kind -eq 'Service') { $serviceGroups } else { $taskGroups }
        foreach ($group in $catalog.Keys) {
            if (!$Restore -and $group -notin $Groups) { continue }
            foreach ($name in $catalog[$group]) {
                $id = "$kind/$name"
                $original = Get-OriginalState $id
                if ($Restore -and !$original) { continue }
                if ($kind -eq 'Service') {
                    if ($original -and ($original.Mode -isnot [string] -or
                        $original.Mode -notin 'auto','delayed-auto','demand','disabled' -or
                        $original.Running -isnot [bool] -or ($original.Running -and $original.Mode -eq 'disabled'))) { throw "Invalid backup for $id" }
                    $before = Get-ManagedServiceState $name
                    if (!$before) { continue }
                    $after = @{ Name = $name; Mode = 'disabled'; Running = $false }
                    if ($Restore) {
                        $after.Mode = $original.Mode
                        $after.Running = $original.Running
                    }
                    # Only change startup mode for the VS collector, even during recovery.
                    if ($group -eq 'VisualStudioTelemetry') { $after.Running = $before.Running }
                    if ($before.Mode -eq $after.Mode -and $before.Running -eq $after.Running) { continue }
                } else {
                    if ($original -and $original.Enabled -isnot [bool]) { throw "Invalid backup for $id" }
                    $task = Get-ManagedTask $name
                    if (!$task) { continue }
                    $before = @{ Enabled = $task.Enabled }
                    $after = @{ Enabled = ($Restore -and $original.Enabled) }
                    if ($before.Enabled -eq $after.Enabled) { continue }
                }
                @{ Id = $id; Kind = $kind; Name = $name; Before = $before; After = $after }
            }
        }
    }
}

function Invoke-MaintenancePlan($Plan, [switch]$Restore) {
    if (!$Restore) {
        foreach ($item in $Plan) { Save-OriginalState $item.Id $item.Before }
    }
    foreach ($item in $Plan) {
        if ($item.Kind -eq 'Service') { Set-ManagedServiceState $item.After }
        else { Set-ManagedTaskEnabled $item.Name $item.After.Enabled }
    }
}

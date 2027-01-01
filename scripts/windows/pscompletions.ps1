# Both the export hook and bootstrap import PSCompletions in the calling script.
# The module's psc wrapper selects the right data directory for the bundled CLI.
function ConvertFrom-LegacyPscList($Rows) {
    $table = $false
    foreach ($row in $Rows) {
        if ($row -isnot [string]) {
            if ($null -eq $row) { throw 'Empty psc list row.' }
            $row
            continue
        }
        foreach ($line in $row -split '\r?\n') {
            if ([string]::IsNullOrWhiteSpace($line)) { continue }
            if ($line -match '^\s*Completion\s+Alias\s*$') { $table = $true; continue }
            if ($table -and $line -match '^\s*-+\s+-+\s*$') { continue }
            if (-not $table -or $line -notmatch '^\s*(\S+)\s+(\S+)\s*$') {
                throw 'Unexpected legacy psc list output.'
            }
            [pscustomobject]@{ completion = $Matches[1]; alias = $Matches[2] }
        }
    }
}

function ConvertTo-PscEntries($Rows, [switch]$JsonList, [switch]$Manifest) {
    $seen = @{}
    foreach ($row in $Rows) {
        $name = $row.completion
        if ($JsonList -and $null -eq $name) { $name = $row.name }
        if ($name -isnot [string] -or $name -notmatch '^[a-z0-9_][a-z0-9._+-]*\z' -or $seen.ContainsKey($name)) {
            throw 'Invalid or duplicate completion name.'
        }
        $seen[$name] = $true
        $aliases = $row.alias
        if ($Manifest -and $null -eq $aliases) { $aliases = $name }
        if (($JsonList -and $aliases -isnot [array]) -or -not @($aliases).Count) {
            throw "Invalid alias list for $name."
        }
        $unique = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        foreach ($alias in @($aliases)) {
            if ($alias -isnot [string] -or [string]::IsNullOrWhiteSpace($alias) -or
                $alias -match '^[\s-]|[\r\n\x00]|\s\z' -or -not $unique.Add($alias)) {
                throw "Invalid or duplicate alias for $name."
            }
        }
        # Keep existing manifests stable and retain each multi-word alias as one argument.
        if ($unique.Count -eq 1) { $aliases = @($aliases)[0] }
        [pscustomobject]@{ completion = $name; alias = $aliases }
    }
}

function Get-PscInventory {
    # The startup script can appear as another PSCompletions module with version 0.0.
    $command = Get-Command psc -Module PSCompletions -CommandType Function -ErrorAction Ignore
    $modern = $command.Module.Version.Major -ge 8
    $arguments = @('list')
    if ($modern) { $arguments += '--json' }
    $global:LASTEXITCODE = 0
    $output = @(psc @arguments)
    if (-not $? -or $LASTEXITCODE -ne 0) { throw 'psc list failed.' }

    if ($modern) {
        $response = ConvertFrom-Json -InputObject ($output -join [Environment]::NewLine) -NoEnumerate
        if ($response -isnot [pscustomobject] -or $response.ok -eq $false -or
            $response.data.completions -isnot [array]) {
            throw 'Unexpected psc list --json response.'
        }
        $rows = $response.data.completions
    } else {
        $rows = @(ConvertFrom-LegacyPscList $output)
    }
    [pscustomobject]@{
        Modern = $modern
        Items = @(ConvertTo-PscEntries $rows -JsonList:$modern)
    }
}

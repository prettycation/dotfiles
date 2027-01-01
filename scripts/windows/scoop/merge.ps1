# A group is a pair of projections, each keyed by setting name. An absent key,
# an empty string and JSON null have distinct representations in both projections.
foreach ($policy in 'flow', 'windhawk') {
    if (Test-Path -LiteralPath "$PSScriptRoot/$policy.ps1") { . "$PSScriptRoot/$policy.ps1" }
}

function Add-Setting($Groups, $Group, $Key, $Repository, $Local, $Field = $Key) {
    if (-not $Groups.Contains($Group)) {
        $Groups[$Group] = @{ Repository = @{}; Local = @{}; Managed = [Collections.Generic.List[string]]::new() }
    }
    $Groups[$Group].Managed.Add($Key)
    if ($Repository.Contains($Field)) { $Groups[$Group].Repository[$Key] = $Repository[$Field] }
    if ($null -ne $Local -and $Local.Contains($Field)) { $Groups[$Group].Local[$Key] = $Local[$Field] }
}

function ConvertTo-CanonicalValue($Value) {
    if ($Value -is [Collections.IDictionary]) {
        $sorted = [ordered]@{}
        $keys = [string[]]@($Value.psbase.Keys)
        [Array]::Sort($keys, [StringComparer]::Ordinal)
        foreach ($name in $keys) { $sorted[$name] = ConvertTo-CanonicalValue $Value[$name] }
        return $sorted
    }
    if ($Value -is [array]) {
        $items = [Collections.Generic.List[object]]::new()
        foreach ($element in $Value) { $items.Add((ConvertTo-CanonicalValue $element)) }
        return ,$items.ToArray()
    }
    return $Value
}

function Get-GroupHash($Values) {
    return Get-TextHash (ConvertTo-Json -InputObject (ConvertTo-CanonicalValue $Values) -Compress -Depth 90)
}

function Get-RepositoryHash($Pair, $ValuesHash) {
    # A managed key with no value is an explicit removal. Keep existing
    # fingerprints for value-only groups and ignore the order of removals.
    if ($Pair.Managed.Count -eq $Pair.Repository.psbase.Count) { return $ValuesHash }
    $removed = @{}
    foreach ($key in $Pair.Managed) {
        if (-not $Pair.Repository.Contains($key)) { $removed[$key] = $true }
    }
    return Get-GroupHash @($ValuesHash, $removed)
}

function Get-MergePlan($Groups, $Previous, $Initialize, $Deleted, $HasBaseline) {
    $accepted = @{}
    $writes = [ordered]@{}
    $pending = [Collections.Generic.List[string]]::new()
    if ($Deleted -and $ApplyRepository) {
        if ($ApplyRepository.Count -ne 1 -or $ApplyRepository[0] -ne '*' -or $KeepLocal) {
            throw "deploy: deleted Flow file requires -ApplyRepository '*' to restore all managed settings"
        }
        $Initialize = $true
        $ApplyRepository = @()
    }
    foreach ($choice in @($KeepLocal) + @($ApplyRepository)) {
        if ($choice -and (-not $Groups.Contains($choice) -or ($choice -in $KeepLocal -and $choice -in $ApplyRepository))) {
            throw 'deploy: unknown or contradictory merge decision'
        }
    }
    foreach ($name in $Groups.psbase.Keys) {
        $pair = $Groups[$name]
        $valuesHash = Get-GroupHash $pair.Repository
        $repoHash = Get-RepositoryHash $pair $valuesHash
        $old = $Previous[$name]
        if ($old -isnot [Collections.IDictionary] -or -not $old.repo -or -not $old.local) { $old = $null }
        $apply = $Initialize -or $name -in $ApplyRepository
        if ($old -and $repoHash -ceq $old.repo -and -not $apply -and $name -notin $KeepLocal) {
            # A local edit alone never advances the accepted value.
            $accepted[$name] = $old
            continue
        }

        $localHash = Get-GroupHash $pair.Local
        if ($name -in $KeepLocal -or $valuesHash -ceq $localHash) {
            $accepted[$name] = @{ repo = $repoHash; local = $localHash }
            continue
        }

        # Retained styles count as local edits, but can also make the proposed
        # group identical to the current one. First use still requires a decision.
        $after = $pair.Repository.Clone()
        foreach ($key in $pair.Local.psbase.Keys) {
            if ($key -notin $pair.Managed) { $after[$key] = $pair.Local[$key] }
        }
        $afterHash = Get-GroupHash $after
        $converged = $old -and $afterHash -ceq $localHash
        $repoOnly = $old -and $localHash -ceq $old.local
        $newGroup = $HasBaseline -and -not $Previous.Contains($name) -and -not $pair.Local.psbase.Count
        $canApply = $apply -or $converged -or (-not $Deleted -and ($repoOnly -or $newGroup))
        if ($canApply) {
            if ($afterHash -cne $localHash) { $writes[$name] = $pair }
            $accepted[$name] = @{ repo = $repoHash; local = $afterHash }
        } else {
            $accepted[$name] = $old ?? @{ pending = $true }
            $pending.Add($name)
        }
    }
    return @{ Accepted = $accepted; Writes = $writes; Pending = $pending }
}

function Merge-SettingsFile($Item, [byte[]]$Bytes, $Mapping, $Install) {
    $path = $Item.Target
    $key = $Item.Key + '|' + (Get-TextHash $path.ToUpperInvariant())
    $previous = $baseline.entries[$key]
    # Dropping the last managed group leaves an empty but valid deployment history.
    $hasBaseline = $previous -is [Collections.IDictionary]
    if (-not $hasBaseline) { $previous = @{} }
    $remove = if ($Mapping.remove_settings) { $Mapping.remove_settings[$Item.Output] }
    $isFlow = $Item.Policy -eq 'flow'
    for ($attempt = 0; $attempt -lt 3; $attempt++) {
        $runtimePaths = $null
        $guard = $null
        try {
            $exists = [IO.File]::Exists($path)
            $original = if ($exists) { ,([IO.File]::ReadAllBytes($path)) }
            $before = if ($exists) { Get-Hash $original }
            if ($isFlow) {
                $document = Get-FlowDocument $Bytes $original $remove $Item.Private
            } else {
                $document = Get-WindhawkDocument $Bytes $original $remove $path
            }
            if ($Item.Private) {
                # Only an explicit private refresh can reach here. Do not fingerprint
                # the credential, even in the merge baseline.
                $plan = @{ Writes = $document.Groups; Pending = @() }
            } else {
                $initialize = $isFlow -and -not $exists -and -not $hasBaseline
                $deleted = $isFlow -and -not $exists -and $hasBaseline
                $plan = Get-MergePlan $document.Groups $previous -Initialize $initialize -Deleted $deleted -HasBaseline $hasBaseline
                if ($document.Validate -and $plan.Writes.psbase.Count) {
                    foreach ($group in (& $document.Validate $document $plan.Writes)) {
                        $plan.Writes.Remove($group)
                        $plan.Pending.Add($group)
                        if ($previous.Contains($group)) { $plan.Accepted[$group] = $previous[$group] }
                        else { $plan.Accepted.Remove($group) }
                    }
                }
                if ($isFlow -and $Item.Output -eq 'Settings/Settings.json' -and
                    (-not $deleted -or $plan.Writes.psbase.Count)) {
                    $runtimePaths = Add-FlowRuntimes $document.Local['PluginSettings'] $plan.Writes
                }
            }
            $updated = $null
            if ($plan.Writes.psbase.Count) {
                if ($isFlow -and (Test-FlowRunning)) {
                    if ($plan.Pending.Count) { Show-Result 'pending' ("review groups: " + ($plan.Pending -join ', ')) }
                    throw 'deploy: Flow running, retry after exit'
                }
                $updated = if ($isFlow) {
                    ConvertTo-FlowBytes $document $plan.Writes
                } else {
                    ConvertTo-WindhawkBytes $document $plan.Writes
                }
                if ($exists -and (Get-Hash $updated) -ceq $before) { $updated = $null }
            }
            if (-not $Preview) {
                Assert-Installation $Mapping $Install $Item
                if ($exists) {
                    # Block in-place changes while rechecking the snapshot. Share
                    # deletion so that a same-directory atomic replacement can finish.
                    $guard = [IO.File]::Open($path, 'Open', 'Read', 'Read, Delete')
                    if ((Get-Hash ([IO.File]::ReadAllBytes($path))) -cne $before) { continue }
                } elseif ([IO.File]::Exists($path)) { continue }
                if ($null -ne $updated) {
                    if ($isFlow -and (Test-FlowRunning)) { throw 'deploy: Flow running, retry after exit' }
                    if (-not $isFlow) { Assert-ModLibrary $document.Mod $path }
                    if (-not $exists) { [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path)) }
                    Write-AtomicFile $path $updated -ReplaceExisting:$exists -ExpectedHash $before
                    if ((Get-Hash ([IO.File]::ReadAllBytes($path))) -cne (Get-Hash $updated)) { continue }
                }
                if (-not $Item.Private -and (-not $hasBaseline -or
                    (Get-GroupHash $plan.Accepted) -cne (Get-GroupHash $previous))) {
                    $baseline.entries[$key] = $plan.Accepted
                    $script:baselineDirty = $true
                }
            }
            if ($plan.Pending.Count) { Show-Result 'pending' ("review groups: " + ($plan.Pending -join ', ')) }
            if ($null -ne $updated) { Show-Result 'write' 'merge settings' }
            elseif (-not $plan.Pending.Count) { Show-Result 'skip' 'no settings changes' }
            if ($runtimePaths) { return Get-GroupHash $runtimePaths }
            return
        } catch [IO.IOException] {
            # The app can replace or lock the file while a deployment is in progress.
            if ($attempt -lt 2) { Start-Sleep -Milliseconds 80 }
        } finally {
            if ($guard) { $guard.Dispose() }
        }
    }
    throw 'deploy: destination changed or locked, retry later'
}

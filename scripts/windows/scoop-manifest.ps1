# Build only the two shared Scoop sections. No machine inventory is involved.
function Assert-ScoopFields($Object, $Fields, $Label) {
    if ($Object -isnot [System.Management.Automation.PSCustomObject]) { throw "Expected an object for '$Label'." }
    foreach ($field in $Object.PSObject.Properties) {
        if ($field.Name -notin $Fields) { throw "Unknown option '$($field.Name)' in '$Label'." }
    }
}

function Assert-ScoopOptions($Options, $Label) {
    foreach ($option in $Options.psbase.Keys) {
        $value = $Options[$option]
        $valid = switch ($option) {
            'selection' { $value -is [string] -and $value -in 'required', 'default', 'optional' }
            'installMode' { $value -is [string] -and $value -in 'auto', 'manual', 'skip' }
            'requiresAdmin' { $value -is [bool] }
            { $_ -in 'promptOrder', 'installPriority' } {
                ($value -is [int] -or $value -is [long]) -and $value -ge 0 -and $value -le [int]::MaxValue
            }
            default { $value -is [string] }
        }
        if (-not $valid) { throw "Invalid '$option' in '$Label'." }
    }
}

function New-ScoopManifest($Classification) {
    if ($Classification -isnot [System.Management.Automation.PSCustomObject] -or
        ($Classification.schemaVersion -isnot [long] -and $Classification.schemaVersion -isnot [int]) -or
        $Classification.schemaVersion -ne 1 -or $Classification.matchKeyFormat -ne 'bucketAlias/packageName' -or
        $Classification.groups -isnot [System.Management.Automation.PSCustomObject] -or $Classification.buckets -isnot [System.Management.Automation.PSCustomObject]) {
        throw 'Invalid Scoop classification. Check schemaVersion, matchKeyFormat, groups and buckets.'
    }
    $buckets = @(
        foreach ($entry in $Classification.buckets.PSObject.Properties | Sort-Object Name -Culture en-US) {
            [ordered]@{ name = $entry.Name; url = $entry.Value }
        }
    )
    $sources = Get-ScoopSources $buckets
    $defaults = $Classification.defaults
    if ($null -ne $defaults) {
        $fields = 'selection', 'installPriority', 'requiresAdmin', 'installMode'
        Assert-ScoopFields $defaults $fields 'defaults'
        $values = @{}
        foreach ($entry in $defaults.PSObject.Properties) { $values[$entry.Name] = $entry.Value }
        Assert-ScoopOptions $values 'defaults'
    }
    $overrides = @{}
    if ($null -ne $Classification.packageOverrides -and $Classification.packageOverrides -isnot [System.Management.Automation.PSCustomObject]) {
        throw 'Expected a packageOverrides object.'
    }
    foreach ($bucket in $Classification.packageOverrides.PSObject.Properties) {
        if ($bucket.Value -isnot [System.Management.Automation.PSCustomObject]) { throw "Invalid packageOverrides for '$($bucket.Name)'." }
        foreach ($app in $bucket.Value.PSObject.Properties) {
            $key = "$($bucket.Name)/$($app.Name)"
            $fields = 'selection', 'installPriority', 'requiresAdmin', 'installMode', 'ui', 'domain', 'notes'
            Assert-ScoopFields $app.Value $fields $key
            $options = [ordered]@{}
            foreach ($name in $fields) {
                if ($app.Value.PSObject.Properties[$name]) { $options[$name] = $app.Value.$name }
            }
            Assert-ScoopOptions $options $key
            $overrides[$key] = $options
        }
    }

    $owners = @{}
    $groups = @{}
    foreach ($entry in $Classification.groups.PSObject.Properties) {
        $id = $entry.Name
        $definition = $entry.Value
        if ([string]::IsNullOrWhiteSpace($id)) { throw 'Expected a group name.' }
        $fields = 'title', 'description', 'selection', 'promptOrder', 'installPriority', 'buckets', 'ui', 'domain'
        Assert-ScoopFields $definition $fields $id
        $group = [ordered]@{
            title           = $definition.title ?? $id
            description     = $definition.description ?? ''
            selection       = $definition.selection ?? $defaults.selection ?? 'optional'
            promptOrder     = $definition.promptOrder ?? 999
            installPriority = $definition.installPriority ?? $defaults.installPriority ?? 500
        }
        Assert-ScoopOptions $group $id
        $group.buckets = [ordered]@{}
        foreach ($name in 'ui', 'domain') {
            if ($definition.PSObject.Properties[$name]) {
                if ($definition.$name -isnot [string]) { throw "Invalid '$name' in '$id'." }
                $group[$name] = $definition.$name
            }
        }

        if ($null -ne $definition.buckets -and $definition.buckets -isnot [System.Management.Automation.PSCustomObject]) {
            throw "Invalid buckets in '$id'."
        }
        foreach ($list in $definition.buckets.PSObject.Properties | Sort-Object Name -Culture en-US) {
            $bucket = $list.Name
            if ($list.Value -isnot [array]) { throw "Expected package array for '$bucket' in '$id'." }
            $packages = @(
                foreach ($app in $list.Value) {
                    $key = "$bucket/$app"
                    $options = $overrides[$key]
                    $mode = $options.installMode ?? 'auto'
                    Assert-ScoopPackage $bucket $app $mode $sources $owners $id
                    $overrides.Remove($key)
                    if ($mode -eq 'skip') { continue }
                    if ($options.Count) {
                        $group.packageOptions ??= [ordered]@{}
                        $group.packageOptions[$bucket] ??= [ordered]@{}
                        $group.packageOptions[$bucket][$app] = $options
                    }
                    $app
                }
            )
            if ($packages.Count) { $group.buckets[$bucket] = $packages }
        }
        if ($group.buckets.Count) { $groups[$id] = $group }
    }
    if ($overrides.Count) { throw "Overrides without a declared package: $($overrides.Keys -join ', ')." }
    if (-not $groups.Count) { throw 'Refusing to export empty Scoop groups.' }

    $sorted = [ordered]@{}
    $order = @({ $_.Value.promptOrder }, { $_.Value.installPriority }, 'Key')
    foreach ($entry in $groups.GetEnumerator() | Sort-Object -Property $order -Culture en-US) {
        $sorted[$entry.Key] = $entry.Value
    }
    return [ordered]@{ scoopBuckets = $buckets; scoopGroups = $sorted }
}

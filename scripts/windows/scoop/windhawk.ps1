function Read-ModIni([byte[]]$Bytes) {
    if ($Bytes.Length -lt 2 -or $Bytes[0] -ne 255 -or $Bytes[1] -ne 254) { throw 'deploy: expected UTF-16LE mod INI' }
    try {
        $text = [Text.UnicodeEncoding]::new($false, $true, $true).GetString($Bytes, 2, $Bytes.Length - 2)
    } catch [Text.DecoderFallbackException] { throw 'deploy: invalid UTF-16LE mod INI' }
    $separator = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }
    [object[]]$lines = $text -split '\r?\n'
    $sections = @{}
    $section = $null
    for ($i = 0; $i -lt $lines.Length; $i++) {
        $line = $lines[$i]
        if ($line -match '^\s*([;#]|$)') { continue }
        if ($line -match '^\s*\[([^\]]+)\]\s*$') {
            $section = $Matches[1]
            if ($sections.Contains($section)) { throw 'deploy: duplicate mod section' }
            $sections[$section] = @{ Data = [ordered]@{}; Index = @{}; Insert = $i + 1 }
        } elseif ($section -and $line -match '^\s*([^=]+?)\s*=(.*)$') {
            $block = $sections[$section]
            $name = $Matches[1]
            if ($block.Data.Contains($name)) { throw 'deploy: duplicate mod key' }
            $block.Data[$name] = $Matches[2]
            $block.Index[$name] = $i
            $block.Insert = $i + 1
        } else { throw 'deploy: malformed mod INI' }
    }
    if (-not $sections.Mod) { throw 'deploy: missing mod section' }
    return @{ Sections = $sections; Lines = $lines; Separator = $separator }
}

function Assert-ModLibrary($Mod, $Path) {
    $dir = [IO.Path]::GetDirectoryName($Path)
    $name = [IO.Path]::GetFileNameWithoutExtension($Path)
    $dll = $Mod.LibraryFileName
    if (-not $dll -or $dll -notmatch '^[\w.+-]+\.dll$' -or
        -not $dll.StartsWith($name + '_', [StringComparison]::OrdinalIgnoreCase)) {
        throw 'deploy: invalid local mod (invalid mod library reference)'
    }
    $directories = switch ($Mod.Architecture) {
        'x86-64' { '64' }
        'x86' { '32' }
        'arm64' { 'arm64' }
        default { '32'; '64'; 'arm64' }
    }
    foreach ($arch in $directories) {
        if ([IO.File]::Exists((Join-Within $dir "$arch/$dll"))) { return }
    }
    throw 'deploy: uninstalled mod or missing DLL'
}

function Get-ModSettingGroup($Key) {
    $name = $Key -replace '^((?:controlStyles|webContentStyles|resourceVariables)\[\d+\])\..*$', '$1'
    return "Settings.$name"
}

function Get-TaskbarSequenceLength($Settings, $Prefix, $Suffix = '') {
    $length = 0
    while ($Settings["$Prefix[$length]$Suffix"]) { $length++ }
    return $length
}

function Get-TaskbarSequenceConflicts($Local, $After, $Prefix, $Suffix = '', $Required = @{}) {
    # The reader stops at the first empty slot. Find how far it can reach
    # if we keep every proposed deletion local. Comments occupy a slot.
    $localEnd = Get-TaskbarSequenceLength $Local $Prefix $Suffix
    $limit = $localEnd
    while ($Local["$Prefix[$limit]$Suffix"] -or $After["$Prefix[$limit]$Suffix"]) { $limit++ }

    # An existing entry past a local gap can stay hidden unless a new
    # style needs its target. Leave the local gap itself alone.
    $last = -1
    $pattern = '^' + [regex]::Escape($Prefix) + '\[(0|[1-9][0-9]*)\]' + [regex]::Escape($Suffix) + '$'
    foreach ($key in $After.psbase.Keys) {
        if (-not $After[$key] -or $key -notmatch $pattern) { continue }
        $index = $Matches[1] -as [int]
        if ($null -eq $index) { continue }
        if ($index -ge $localEnd -and $Local[$key] -and -not $Required[$key]) { continue }
        if ($index -ge $limit) { $key }
        elseif ($index -gt $last) { $last = $index }
    }
    for ($i = 0; $i -lt $last; $i++) {
        $key = "$Prefix[$i]$Suffix"
        if (-not $After[$key]) { $key }
    }
}

function Get-BlockedTaskbarGroups($Document, $Writes) {
    $local = $Document.Ini.Sections.Settings.Data ?? @{}
    $after = @{} + $local
    $changes = (Get-ModChanges $Writes).Settings
    foreach ($key in $changes.psbase.Keys) { $after[$key] = $changes[$key] }

    # A blocked style keeps its entire group local, including the target.
    # Check those first so the outer list sees the targets we will write.
    $requiredTargets = @{}
    foreach ($group in $Writes.psbase.Keys) {
        if ($group -notmatch '^Settings\.(controlStyles\[(0|[1-9][0-9]*)\])$') { continue }
        $target = "$($Matches[1]).target"
        $styles = "$($Matches[1]).styles"
        # A reachable addition must fill the first empty local style slot.
        $firstEmpty = Get-TaskbarSequenceLength $local $styles
        $addsStyle = $after["$styles[$firstEmpty]"]
        if (($addsStyle -and -not $after[$target]) -or (Get-TaskbarSequenceConflicts $local $after $styles)) {
            $group
            $after[$target] = $local[$target]
        } elseif ($addsStyle) {
            $requiredTargets[$target] = $true
        }
    }
    foreach ($key in Get-TaskbarSequenceConflicts $local $after 'controlStyles' '.target' -Required $requiredTargets) {
        Get-ModSettingGroup $key
    }
    foreach ($list in 'styleConstants', 'themeResourceVariables') {
        foreach ($key in Get-TaskbarSequenceConflicts $local $after $list) { "Settings.$key" }
    }
}

function Get-WindhawkDocument($Bytes, $Original, $Remove, $Path) {
    $repo = (Read-ModIni $Bytes).Sections
    $settings = $repo.Settings.Data ?? @{}
    foreach ($key in $Remove) {
        if (-not $key -or $settings.Contains($key)) { throw 'deploy: invalid mod removal' }
    }
    if ($null -eq $Original) { throw 'deploy: uninstalled mod' }
    try { $ini = Read-ModIni $Original }
    catch {
        if ($_.Exception.Message -notmatch '^deploy: (.+)$') { throw }
        throw "deploy: invalid local mod ($($Matches[1]))"
    }
    $mod = $ini.Sections.Mod.Data
    Assert-ModLibrary $mod $Path
    $groups = [ordered]@{}
    if ($repo.Mod.Data.Contains('Disabled')) {
        Add-Setting $groups 'Mod.Disabled' 'Mod.Disabled' $repo.Mod.Data $mod 'Disabled'
    }
    foreach ($key in @($settings.psbase.Keys) + @($Remove)) {
        if (-not $key) { continue }
        $group = Get-ModSettingGroup $key
        Add-Setting $groups $group "Settings.$key" $settings $null $key
    }
    # A new local style changes the meaning of a managed target. Compare the
    # entire group, but grant write access only to declared keys and removals.
    $local = $ini.Sections.Settings.Data ?? @{}
    foreach ($key in $local.psbase.Keys) {
        $pair = $groups[(Get-ModSettingGroup $key)]
        if ($pair) { $pair.Local["Settings.$key"] = $local[$key] }
    }
    $document = @{ Groups = $groups; Ini = $ini; Mod = $mod }
    if ([IO.Path]::GetFileName($Path) -eq 'windows-11-taskbar-styler.ini') {
        $document.Validate = ${function:Get-BlockedTaskbarGroups}
    }
    return $document
}

function Get-ModChanges($Writes) {
    $changes = @{ Mod = [ordered]@{}; Settings = [ordered]@{} }
    foreach ($pair in $Writes.psbase.Values) {
        foreach ($key in $pair.Managed) {
            $section, $name = $key -split '\.', 2
            $changes[$section][$name] = $pair.Repository[$key]
        }
    }
    return $changes
}

function ConvertTo-WindhawkBytes($Document, $Writes) {
    $ini = $Document.Ini
    $changes = Get-ModChanges $Writes
    if ($changes.Settings.psbase.Count) {
        $now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
        if ($now -eq $Document.Mod.SettingsChangeTime) { $now++ }
        $changes.Mod.SettingsChangeTime = [string]$now
    }
    $insert = @{}
    foreach ($section in 'Mod', 'Settings') {
        $block = $ini.Sections[$section]
        foreach ($name in $changes[$section].psbase.Keys) {
            $value = $changes[$section][$name]
            $line = if ($null -ne $value) { "$name=$value" }
            if ($block -and $block.Index.Contains($name)) {
                $ini.Lines[$block.Index[$name]] = $line
            } elseif ($line) {
                $at = if ($block) { $block.Insert } else { $ini.Lines.Length }
                if (-not $insert.Contains($at)) { $insert[$at] = @() }
                if (-not $block -and '[Settings]' -notin $insert[$at]) { $insert[$at] += '[Settings]' }
                $insert[$at] += $line
            }
        }
    }
    $lines = for ($i = 0; $i -le $ini.Lines.Length; $i++) {
        if ($insert.Contains($i)) { $insert[$i] }
        if ($null -ne $ini.Lines[$i]) { $ini.Lines[$i] }
    }
    return ConvertTo-Bytes ([Text.Encoding]::Unicode) ($lines -join $ini.Separator)
}

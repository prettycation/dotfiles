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

function Test-TaskbarStyleSequence($Group, $Local, $After) {
    # Taskbar Styler stops at the first missing or empty style. A // comment
    # occupies a slot, so the reader continues to the next index.
    $localEnd = $end = 0
    while ($Local["$Group.styles[$localEnd]"]) { $localEnd++ }
    while ($After["$Group.styles[$end]"]) { $end++ }

    # Only count keys the reader can address. Leave existing gaps alone
    # unless the merge hides a new or previously readable style.
    $pattern = '^' + [regex]::Escape($Group) + '\.styles\[(0|[1-9][0-9]*)\]$'
    foreach ($key in $After.psbase.Keys) {
        if (-not $After[$key] -or $key -notmatch $pattern) { continue }
        $index = $Matches[1] -as [int]
        if ($null -eq $index -or $index -le $end) { continue }
        if ($index -lt $localEnd -or -not $Local[$key]) { return $false }
    }
    return $true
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
    $isTaskbarStyler = [IO.Path]::GetFileName($Path) -eq 'windows-11-taskbar-styler.ini'
    foreach ($key in @($settings.psbase.Keys) + @($Remove)) {
        if (-not $key) { continue }
        $group = Get-ModSettingGroup $key
        Add-Setting $groups $group "Settings.$key" $settings $null $key
        if ($isTaskbarStyler -and $group -match '^Settings\.controlStyles\[(0|[1-9][0-9]*)\]$') {
            $groups[$group].Validate = ${function:Test-TaskbarStyleSequence}
        }
    }
    # A new local style changes the meaning of a managed target. Compare the
    # entire group, but grant write access only to declared keys and removals.
    $local = $ini.Sections.Settings.Data ?? @{}
    foreach ($key in $local.psbase.Keys) {
        $pair = $groups[(Get-ModSettingGroup $key)]
        if ($pair) { $pair.Local["Settings.$key"] = $local[$key] }
    }
    return @{ Groups = $groups; Ini = $ini; Mod = $mod }
}

function ConvertTo-WindhawkBytes($Document, $Writes) {
    $ini = $Document.Ini
    $changes = @{ Mod = [ordered]@{}; Settings = [ordered]@{} }
    foreach ($pair in $Writes.psbase.Values) {
        foreach ($key in $pair.Managed) {
            $section, $name = $key -split '\.', 2
            $changes[$section][$name] = $pair.Repository[$key]
        }
    }
    if ($changes.Settings.Count) {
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

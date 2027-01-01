function Test-FlowRunning {
    return $null -ne (Get-Process -Name Flow.Launcher -ErrorAction SilentlyContinue)
}

function Get-FlowRuntime($LocalPath, $Package, $Executable) {
    # Leave unrecognized values alone if Flow changes its settings schema.
    if ($null -ne $LocalPath -and $LocalPath -isnot [string]) { return }
    if ($LocalPath -is [string] -and [IO.Path]::IsPathFullyQualified($LocalPath)) {
        # Leave network and device paths alone without probing them on every save.
        if ($LocalPath -match '^[\\/]{2}' -or [IO.File]::Exists($LocalPath)) { return $LocalPath }
    }
    foreach ($scope in 'User', 'Global') {
        try {
            $install = Get-Installation @{ scoop_app = $Package; current_path = '' } $false $scope
            $file = Join-Within $install.Current $Executable
            if ([IO.File]::Exists($file)) {
                # Keep the stable junction in Flow's settings across Scoop upgrades.
                return [IO.Path]::Combine($roots[$scope], 'apps', $Package, 'current', $Executable)
            }
        } catch {
            # An absent or broken optional runtime must not block other settings.
            continue
        }
    }
}

function Add-FlowRuntimes($Settings, $Writes) {
    # Paths belong to this machine. Recheck each new snapshot independently
    # of repository decisions and include only their hash in the render cache.
    if ($null -eq $Settings) { $Settings = @{} }
    if ($Settings -isnot [Collections.IDictionary]) {
        throw 'deploy: unexpected Flow object type'
    }
    $paths = [ordered]@{
        PythonExecutablePath = Get-FlowRuntime $Settings['PythonExecutablePath'] 'python312' 'pythonw.exe'
        NodeExecutablePath = Get-FlowRuntime $Settings['NodeExecutablePath'] 'nodejs-lts' 'node.exe'
    }
    foreach ($field in $paths.Keys) {
        if ($paths[$field] -and $paths[$field] -cne $Settings[$field]) {
            $key = "PluginSettings.$field"
            Add-Setting $Writes $key $key $paths $Settings $field
        }
    }
    return $paths
}

# PowerShell before 7.5 converts timestamp strings to local DateTime values.
# Parse with the bundled Json.NET reader to keep the app's original strings.
function Read-FlowValue($Reader) {
    switch ($Reader.TokenType.ToString()) {
        'StartObject' {
            $obj = [Collections.Specialized.OrderedDictionary]::new([StringComparer]::Ordinal)
            while ($Reader.Read() -and $Reader.TokenType -ne 'EndObject') {
                if ($Reader.TokenType -ne 'PropertyName') { throw 'deploy: invalid JSON property' }
                $name = $Reader.Value
                if (-not $Reader.Read()) { throw 'deploy: incomplete JSON' }
                $obj.Add($name, (Read-FlowValue $Reader))
            }
            if ($Reader.TokenType -ne 'EndObject') { throw 'deploy: incomplete JSON' }
            return $obj
        }
        'StartArray' {
            $items = [Collections.Generic.List[object]]::new()
            while ($Reader.Read() -and $Reader.TokenType -ne 'EndArray') {
                $items.Add((Read-FlowValue $Reader))
            }
            if ($Reader.TokenType -ne 'EndArray') { throw 'deploy: incomplete JSON' }
            return ,$items.ToArray()
        }
        { $_ -in 'String','Integer','Float','Boolean','Null' } { return $Reader.Value }
        default { throw 'deploy: invalid JSON value' }
    }
}

function Read-FlowSettings([byte[]]$Bytes) {
    $text = [Text.UTF8Encoding]::new($false, $true).GetString($Bytes).TrimStart([char]0xfeff)
    $reader = [Newtonsoft.Json.JsonTextReader]::new([IO.StringReader]::new($text))
    try {
        $reader.DateParseHandling = 'None'
        if (-not $reader.Read() -or $reader.TokenType -ne 'StartObject') { throw 'deploy: expected Flow JSON object' }
        $settings = Read-FlowValue $reader
        if ($reader.Read()) { throw 'deploy: unexpected trailing JSON' }
        return $settings
    } finally { $reader.Close() }
}

function Test-FlowSetting($Key) {
    if ($Key -match '(^|\.)(CommandHistory|BoostHomeFolderScore|LastIndexTime|ActivateTimes)(\.|$)' -or
        $Key -match '^(ReleaseNotesVersion|FirstLaunch|Window(Left|Top)|SettingWindow(Width|Height|Top|Left|State)|Previous(Screen|Dpi).*)$' -or
        $Key -match '(Password|Token|Secret|UserName|ApiKey)(\.|$)') { return $false }
    if ($Key -match '^PluginSettings\.') {
        return $Key -match '^PluginSettings\.Plugins\.[\w-]+\.(ActionKeywords|Priority|SearchDelayTime|Disabled|HomeDisabled)$'
    }
    return $Key -match '^[\w-]+(\.[\w-]+)*$'
}

function Add-FlowFields($Groups, $Repository, $Local, $Prefix = '') {
    foreach ($field in $Repository.psbase.Keys) {
        $key = $Prefix + $field
        if ($field -notmatch '^[\w-]+$' -or $field -in 'CommandHistory','LastIndexTime','ActivateTimes','BoostHomeFolderScore') { continue }
        if ($Repository[$field] -is [Collections.IDictionary]) {
            $child = $null
            if ($null -ne $Local) { $child = $Local[$field] }
            if ($null -ne $child -and $child -isnot [Collections.IDictionary]) {
                throw 'deploy: unexpected Flow object type'
            }
            Add-FlowFields $Groups $Repository[$field] $child "$key."
        } elseif ($key -in 'PluginSettings','PluginSettings.Plugins','Proxy' -or
                  ($null -ne $Local -and $Local[$field] -is [Collections.IDictionary])) {
            throw 'deploy: unexpected Flow object type'
        } elseif (Test-FlowSetting $key) {
            $group = $key -replace '^(CustomBrowser|CustomExplorer)(List|Index)$', '$1'
            Add-Setting $Groups $group $key $Repository $Local $field
        }
    }
}

function Get-FlowDocument($Bytes, $Original, $Remove, $Private) {
    $repo = Read-FlowSettings $Bytes
    $local = if ($null -eq $Original) { [ordered]@{} } else { Read-FlowSettings $Original }
    $groups = [ordered]@{}
    if ($Private) {
        $token = $repo['GithubApiToken']
        if ($token -isnot [string] -or [string]::IsNullOrWhiteSpace($token)) {
            throw 'deploy: private inputs require explicit refresh'
        }
        if ($token -cne $local['GithubApiToken']) { Add-Setting $groups GithubApiToken GithubApiToken $repo $local }
    } else {
        foreach ($prefix in 'CustomBrowser', 'CustomExplorer') {
            if ($repo.Contains($prefix + 'List') -xor $repo.Contains($prefix + 'Index')) {
                throw 'deploy: incomplete Flow selection group'
            }
            if ($repo.Contains($prefix + 'List')) {
                $index = $repo[$prefix + 'Index']
                $list = $repo[$prefix + 'List']
                if ($list -isnot [array] -or $index -isnot [long] -or $index -lt 0 -or $index -ge $list.Count) {
                    throw 'deploy: invalid Flow selection'
                }
            }
        }
        Add-FlowFields $groups $repo $local
        foreach ($key in $Remove) {
            if (-not (Test-FlowSetting $key) -or $groups.Contains($key) -or
                $key -match '^(CustomBrowser|CustomExplorer)(List|Index)$|^(PluginSettings|Proxy)$') {
                throw 'deploy: invalid Flow removal'
            }
            $parent = $local
            $parts = $key.Split('.')
            foreach ($part in $parts | Select-Object -SkipLast 1) {
                if ($null -eq $parent) { break }
                $parent = $parent[$part]
                if ($null -ne $parent -and $parent -isnot [Collections.IDictionary]) { throw 'deploy: invalid Flow removal' }
            }
            if ($null -ne $parent -and $parent[$parts[-1]] -is [Collections.IDictionary]) { throw 'deploy: invalid Flow removal' }
            Add-Setting $groups $key $key @{} $parent $parts[-1]
        }
    }
    return @{ Groups = $groups; Local = $local; Repository = $repo }
}

function ConvertTo-FlowBytes($Document, $Writes) {
    foreach ($pair in $Writes.psbase.Values) {
        foreach ($key in @($pair.Repository.psbase.Keys) + @($pair.Local.psbase.Keys) | Sort-Object -Unique) {
            $parent = $Document.Local
            $source = $Document.Repository
            $parts = $key.Split('.')
            foreach ($part in $parts | Select-Object -SkipLast 1) {
                $source = if ($source) { $source[$part] }
                if ($null -eq $parent[$part]) {
                    $parent[$part] = [ordered]@{}
                    if ($part -eq $parts[2] -and $parts[1] -eq 'Plugins') {
                        # Seed identity only on a new plugin. Updates belong to Flow.
                        foreach ($field in 'ID','Name','Version') {
                            if ($source.Contains($field)) { $parent[$part][$field] = $source[$field] }
                        }
                    }
                }
                $parent = $parent[$part]
            }
            if ($pair.Repository.Contains($key)) { $parent[$parts[-1]] = $pair.Repository[$key] }
            else { $parent.Remove($parts[-1]) }
        }
    }
    $json = ConvertTo-Json -InputObject $Document.Local -Depth 90 -WarningAction Stop
    return ,([Text.Encoding]::UTF8.GetBytes($json + [Environment]::NewLine))
}

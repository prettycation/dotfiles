# Both exporters update the same file. Keep unrelated JSON values verbatim,
# including dates, large numbers and fields from newer versions of the manifest.
function Update-PackageManifest([string]$Path, [Collections.IDictionary]$Sections) {
    $path = [IO.Path]::GetFullPath($Path)
    $mutex = [Threading.Mutex]::new($false, 'Local\prettycation.dotfiles.windows-packages')
    $locked = $false
    try {
        try { $locked = $mutex.WaitOne(30000) }
        catch [Threading.AbandonedMutexException] { $locked = $true }
        if (-not $locked) { throw 'Timed out waiting for the Windows package manifest.' }

        $fields = [ordered]@{}
        $original = $null
        if ([IO.File]::Exists($path)) {
            $original = [IO.File]::ReadAllText($path, [Text.UTF8Encoding]::new($false, $true))
            $document = [Text.Json.JsonDocument]::Parse($original)
            try {
                foreach ($field in $document.RootElement.EnumerateObject()) {
                    if ($fields.Contains($field.Name)) { throw "Duplicate manifest field '$($field.Name)'." }
                    $fields[$field.Name] = $field.ToString()
                }
            } finally { $document.Dispose() }
        }

        $json = ConvertTo-Json -InputObject $Sections -Depth 30 -WarningAction Stop
        $document = [Text.Json.JsonDocument]::Parse($json)
        try {
            foreach ($field in $document.RootElement.EnumerateObject()) {
                $fields[$field.Name] = $field.ToString()
            }
        } finally { $document.Dispose() }

        $newline = [Environment]::NewLine
        $output = "{$newline  " + ($fields.psbase.Values -join ",$newline  ") + "$newline}$newline"
        if ($original -ceq $output) { return }

        $parent = [IO.Path]::GetDirectoryName($path)
        [void][IO.Directory]::CreateDirectory($parent)
        $temp = [IO.Path]::Combine($parent, [IO.Path]::GetRandomFileName())
        try {
            [IO.File]::WriteAllText($temp, $output)
            if ($null -eq $original) {
                [IO.File]::Move($temp, $path)
            } else {
                [IO.File]::Replace($temp, $path, [NullString]::Value)
            }
        } finally { [IO.File]::Delete($temp) }
    } finally {
        if ($locked) { $mutex.ReleaseMutex() }
        $mutex.Dispose()
    }
}

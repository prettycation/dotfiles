function Invoke-Template([string]$Text, [switch]$AllowPrivate) {
    # Never include template data, output or child diagnostics in an exception.
    $start = [Diagnostics.ProcessStartInfo]::new('chezmoi')
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardInput = $start.RedirectStandardOutput = $start.RedirectStandardError = $true
    $start.StandardInputEncoding = $start.StandardOutputEncoding = [Text.UTF8Encoding]::new($false)
    foreach ($arg in $chezmoiArgs) { $start.ArgumentList.Add($arg) }
    $start.ArgumentList.Add('execute-template')
    $start.Environment['BW_NOINTERACTION'] = 'true'
    if (-not $AllowPrivate) { [void]$start.Environment.Remove('BW_SESSION') }
    $process = [Diagnostics.Process]::Start($start)
    try {
        $output = $process.StandardOutput.ReadToEndAsync()
        $errors = $process.StandardError.ReadToEndAsync()
        $process.StandardInput.Write($Text)
        $process.StandardInput.Close()
        if (-not $process.WaitForExit(30000)) {
            $process.Kill($true)
            throw 'deploy: template timed out'
        }
        if ($process.ExitCode -ne 0) { throw 'deploy: template failed' }
        return $output.GetAwaiter().GetResult()
    } finally { $process.Dispose() }
}

function Get-Hash([byte[]]$Bytes) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return [Convert]::ToBase64String($sha.ComputeHash($Bytes)) }
    finally { $sha.Dispose() }
}

function Get-TextHash([string]$Text) {
    return Get-Hash ([Text.Encoding]::UTF8.GetBytes($Text))
}

function Get-OutputEncoding([string]$Name) {
    switch ($Name.ToLowerInvariant().Replace('-', '')) {
        { $_ -in '', 'utf8', 'utf8nobom' } { return [Text.UTF8Encoding]::new($false) }
        'utf8bom' { return [Text.UTF8Encoding]::new($true) }
        { $_ -in 'utf16', 'utf16le', 'unicode' } { return [Text.UnicodeEncoding]::new($false, $false) }
        'utf16bom' { return [Text.Encoding]::Unicode }
        'ansi' { return [Text.Encoding]::GetEncoding([Globalization.CultureInfo]::CurrentCulture.TextInfo.ANSICodePage) }
        { $_ -in 'gbk', 'cp936' } { return [Text.Encoding]::GetEncoding(936) }
        default { throw 'deploy: unsupported encoding' }
    }
}

function ConvertTo-Bytes($Encoding, [string]$Text) {
    return ,([byte[]]($Encoding.GetPreamble() + $Encoding.GetBytes($Text)))
}

function ConvertFrom-JsonMap([string]$Text) {
    $options = @{}
    if ($PSVersionTable.PSVersion -ge [version]'7.5') { $options.DateKind = 'String' }
    $map = ConvertFrom-Json -InputObject $Text -AsHashtable -NoEnumerate @options
    if ($map -isnot [Collections.IDictionary]) { throw 'deploy: expected JSON object' }
    return $map
}

function Read-JsonMap($Path) {
    return ConvertFrom-JsonMap ([IO.File]::ReadAllText($Path))
}

function Read-DeployState($Path, $Version) {
    $entries = @{}
    if ([IO.File]::Exists($Path)) {
        try {
            $state = Read-JsonMap $Path
            if ($state.version -gt $Version) { throw 'deploy: newer state version' }
            if ($state.entries -isnot [Collections.IDictionary]) { throw 'invalid entries' }
            if ($state.version -eq $Version) {
                foreach ($key in $state.entries.psbase.Keys) { $entries[$key] = $state.entries[$key] }
            } elseif ($Version -eq 2 -and $state.version -eq 1) {
                # Preserve unrelated v1 keys but distrust size/timestamp-only hits.
                foreach ($key in $state.entries.psbase.Keys) { $entries[$key] = @{} }
            } else { throw 'unsupported state' }
        } catch {
            if ($_.Exception.Message -eq 'deploy: newer state version') { throw }
            Write-Warning 'Invalid deployment state. Treating entries as uninitialized.'
        }
    }
    return @{ version = $Version; entries = $entries }
}

function Write-AtomicFile($Path, [byte[]]$Bytes, [switch]$ReplaceExisting, [string]$ExpectedHash) {
    $parent = [IO.Path]::GetDirectoryName($Path)
    $temp = [IO.Path]::Combine($parent, [IO.Path]::GetRandomFileName())
    try {
        [IO.File]::WriteAllBytes($temp, $Bytes)
        if ($ReplaceExisting) {
            # A writer can still rename another file over the open handle.
            if ($ExpectedHash -and (Get-Hash ([IO.File]::ReadAllBytes($Path))) -cne $ExpectedHash) {
                throw [IO.IOException]::new('Destination replaced during merge')
            }
            [IO.File]::Replace($temp, $Path, [NullString]::Value)
        } else {
            [IO.File]::Move($temp, $Path)
        }
    } finally { [IO.File]::Delete($temp) }
}

function Save-DeployState($Path, $State) {
    $json = ConvertTo-Json -InputObject $State -Depth 10 -Compress
    if ([IO.File]::Exists($Path) -and [IO.File]::ReadAllText($Path) -ceq $json) { return }
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Path))
    Write-AtomicFile $Path ([Text.Encoding]::UTF8.GetBytes($json)) -ReplaceExisting:([IO.File]::Exists($Path))
}

function Get-FileStamp($Path) {
    $info = [IO.FileInfo]::new($Path)
    if ($info.Exists) { return "$($info.Length)/$($info.LastWriteTimeUtc.Ticks)" }
}

function Test-PrivateInputs($Names) {
    if (-not $data.personal) { return $false }
    $checks = foreach ($name in $Names) {
        if ($name -eq 'BW_SESSION') {
            if ([string]::IsNullOrWhiteSpace($env:BW_SESSION)) { return $false }
        } else {
            if ($name -notmatch '^\w+$') { throw 'deploy: invalid private input declaration' }
            '(not (empty (trim (get . "' + $name + '"))))'
        }
    }
    if (-not $checks) { return $true }
    return (Invoke-Template ('{{ and ' + ($checks -join ' ') + ' }}')) -eq 'true'
}

function Get-DesiredFile($Item, $Mapping, $ExistingHash) {
    $rendered = $null
    $bytes = [IO.File]::ReadAllBytes($Item.Source)
    $inputs = @((Get-Hash $bytes), $Mapping.target_encoding, $Item.Policy, $Item.Private, $Item.Target.ToUpperInvariant())
    if ($Item.Template) {
        $text = [Text.Encoding]::UTF8.GetString($bytes).TrimStart([char]0xfeff)
        foreach ($dep in $Mapping.template_dependencies) {
            $inputs += Get-Hash ([IO.File]::ReadAllBytes((Join-Within $sourceRoot $dep)))
        }
        # Re-evaluate public dynamic inputs using chezmoi's actual lookPath and palette.
        if (-not $Item.Private -and $text -match '\blookPath\b|\.catppuccin\b') {
            $rendered = Invoke-Template $text
            $inputs += Get-TextHash $rendered
        }
    }
    if ($Item.Private) {
        # No hashes of low-entropy secrets in the cache. Refresh explicitly after
        # vault changes. Reinitializing the profile also invalidates these entries.
        $inputs += @($data.personal, $data.config, (Get-FileStamp $data.config))
        $ExistingHash = Get-FileStamp $Item.Target
    }
    $signature = Get-TextHash (ConvertTo-Json -InputObject $inputs -Compress)
    $prior = $cache.entries[$Item.Key]
    $hit = $ExistingHash -and $prior.input -ceq $signature -and $prior.output -ceq $ExistingHash
    if ($hit -and -not $Item.Policy -and -not $Force -and -not ($Item.Private -and $RefreshPrivate)) {
        return @{ Hit = $true }
    }
    if ($Item.Private) {
        if ($hit -and -not $RefreshPrivate) { return @{ Hit = $true } }
        if ($Preview -or -not $RefreshPrivate -or -not (Test-PrivateInputs $Item.Private)) {
            throw 'deploy: private inputs require explicit refresh'
        }
    }
    if ($Item.Template) {
        if ($null -eq $rendered) {
            $rendered = if ($text.Contains('{{')) { Invoke-Template $text -AllowPrivate:([bool]$Item.Private) } else { $text }
        }
        if ($Item.Private -and [string]::IsNullOrWhiteSpace($rendered)) { throw 'deploy: empty private render' }
        $bytes = ConvertTo-Bytes (Get-OutputEncoding $Mapping.target_encoding) $rendered
    }
    return @{ Input = $signature; Bytes = $bytes }
}

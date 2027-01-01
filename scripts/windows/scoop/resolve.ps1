# Paths are always resolved relative to the checkout or an identified installation.
function Get-RootSetting($Name, $Default) {
    $paths = [ordered]@{}
    foreach ($scope in 'Process', 'User', 'Machine') {
        $value = [Environment]::GetEnvironmentVariable($Name, $scope)
        if ([string]::IsNullOrWhiteSpace($value)) { continue }
        if (-not [IO.Path]::IsPathFullyQualified($value)) {
            if ($Preview) { Write-Host "$Name [$scope] ignored relative path" }
            continue
        }
        $paths[$scope] = [IO.Path]::GetFullPath($value)
    }
    if (-not $paths.Count) {
        if (-not [IO.Path]::IsPathFullyQualified($Default)) { throw "deploy: No absolute path for $Name" }
        $paths.Default = $Default
    }
    $chosen = @($paths.Keys)[0]
    # An inherited Scoop path can outlive the installation. Never redirect
    # a valid override or a new state directory on the basis of its age.
    if ($Name -ne 'XDG_STATE_HOME') {
        foreach ($scope in $paths.Keys) {
            if ([IO.Directory]::Exists([IO.Path]::Combine($paths[$scope], 'apps'))) {
                $chosen = $scope
                break
            }
        }
    }
    if ($Preview) {
        Write-Host "$Name [$chosen] $($paths[$chosen])"
        foreach ($scope in $paths.Keys) {
            if ($paths[$scope] -ne $paths[$chosen]) { Write-Host "$Name [$scope] differs from selected root" }
        }
    }
    return $paths[$chosen]
}

function Resolve-PhysicalPath([string]$Path) {
    $path = [IO.Path]::GetFullPath($Path)
    $resolved = [IO.Path]::GetPathRoot($path)
    foreach ($part in $path.Substring($resolved.Length).Split('\', [StringSplitOptions]::RemoveEmptyEntries)) {
        $resolved = [IO.Path]::Combine($resolved, $part)
        $info = [IO.FileInfo]::new($resolved)
        if ($info.Attributes -ne -1 -and $info.Attributes.HasFlag([IO.FileAttributes]::ReparsePoint)) {
            $link = if ($PSVersionTable.PSVersion -lt [version]'7.2') {
                Get-Item -LiteralPath (Get-Item -LiteralPath $resolved -Force).Target -Force
            } elseif ($info.Attributes.HasFlag([IO.FileAttributes]::Directory)) {
                [IO.Directory]::ResolveLinkTarget($resolved, $true)
            } else {
                $info.ResolveLinkTarget($true)
            }
            if (-not $link.Exists) { throw 'deploy: broken link' }
            $resolved = $link.FullName
        }
    }
    return $resolved
}

function Test-Within($Root, $Path) {
    return $Path -eq $Root -or $Path.StartsWith($Root.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)
}

function Join-Within($Root, [string]$Child) {
    if ($Child -match '(^|[\\/])\.\.([\\/]|$)|:' -or [IO.Path]::IsPathRooted($Child)) {
        throw 'deploy: invalid relative path'
    }
    $path = Resolve-PhysicalPath ([IO.Path]::Combine($Root, $Child))
    if (-not (Test-Within $Root $path)) { throw 'deploy: link outside allowed directory' }
    return $path
}

function Test-SelectedFile($Mapping, $Relative) {
    if ($Mapping.includes) {
        $included = $false
        foreach ($pattern in $Mapping.includes) {
            # A single star matches one path component, ** can span directories.
            $glob = [regex]::Escape($pattern.Replace('\', '/')).Replace('\*\*/', '(?:.*/)?').Replace('\*\*', '.*').Replace('\*', '[^/]*').Replace('\?', '[^/]')
            if ($Relative -match "^$glob$") { $included = $true; break }
        }
        if (-not $included) { return $false }
    }
    foreach ($pattern in $Mapping.excludes) {
        $pattern = $pattern.Replace('\', '/')
        if ($Relative -like $pattern -or $Relative -like "$pattern/*" -or
            $Relative -like "*/$pattern" -or $Relative -like "*/$pattern/*") { return $false }
    }
    return $true
}

function Get-SelectedMappings($Data) {
    $paused = $Data.deprecated.scoop
    $ignored = foreach ($path in @($Data.deprecated.paths.all) + @($Data.deprecated.paths.windows)) {
        $path -replace '/(\*\*)?$'
    }
    if ($Source) {
        $requested = Resolve-PhysicalPath ([IO.Path]::GetFullPath($Source, $sourceRoot))
        if (-not (Test-Within $sourceRoot $requested)) { throw 'deploy: outside source root' }
    }
    $direct = 0
    $selected = foreach ($mapping in $Data.apps) {
        if ($App -and $App -notin $mapping.name, $mapping.scoop_app) { continue }
        $base = [IO.Path]::GetFullPath($mapping.source_base, $sourceRoot)
        $file = $null
        if ($Source) {
            if (Test-Within $base $requested) {
                $direct++
                $file = $requested
            } elseif ($mapping.template_dependencies -notcontains [IO.Path]::GetRelativePath($sourceRoot, $requested).Replace('\', '/')) {
                continue
            }
        }
        if ($mapping.name -in $paused -or $mapping.scoop_app -in $paused -or
            ($mapping.ignore_path -and $mapping.ignore_path -in $ignored)) {
            if (-not $All) { throw "deploy: $($mapping.name) paused" }
            continue
        }
        @{ Mapping = $mapping; Base = Join-Within $sourceRoot $mapping.source_base; File = $file }
    }
    if (-not $selected) { throw 'deploy: unknown source or app' }
    if ($direct -gt 1 -or ($App -and @($selected).Count -gt 1)) { throw 'deploy: ambiguous mapping' }
    return $selected
}

function Get-SelectedFiles($Selection) {
    $base = $Selection.Base
    $mapping = $Selection.Mapping
    $single = [IO.File]::Exists($base)
    if ($Selection.File -or $single) {
        $path = $Selection.File ?? $base
        if (-not [IO.File]::Exists($path)) { throw 'deploy: missing source file' }
        $files = @(Get-Item -LiteralPath $path -Force)
    } else {
        $files = Get-ChildItem -LiteralPath $base -Recurse -File -Force
    }
    foreach ($file in $files) {
        $relative = if ($single) { $file.Name } else { [IO.Path]::GetRelativePath($base, $file.FullName).Replace('\', '/') }
        if (-not (Test-SelectedFile $mapping $relative)) { continue }
        $template = $relative.EndsWith('.tmpl', [StringComparison]::OrdinalIgnoreCase)
        if ($Source -and -not $Selection.File -and -not $template) { continue }
        $output = if ($single) { [IO.Path]::GetFileName($mapping.current_path ?? $mapping.target_base) } else { $relative -replace '\.tmpl$', '' }
        if (-not $single -and $Selection.File) {
            $other = if ($template) { $output } else { "$relative.tmpl" }
            if ([IO.File]::Exists([IO.Path]::Combine($base, $other)) -and (Test-SelectedFile $mapping $other)) {
                throw 'deploy: ambiguous output'
            }
        }
        $policy = foreach ($pattern in $mapping.merge.psbase.Keys) {
            if ($output -like $pattern) { $mapping.merge[$pattern] }
        }
        if (@($policy).Count -gt 1 -and $policy) { throw 'deploy: ambiguous merge policy' }
        $required = foreach ($name in $mapping.private_inputs.psbase.Keys) {
            if ($name -eq $relative) { $mapping.private_inputs[$name] }
        }
        @{
            Source = Join-Within $sourceRoot ([IO.Path]::GetRelativePath($sourceRoot, $file.FullName))
            Relative = $relative
            Output = $output
            Single = $single
            Template = $template
            Policy = $policy
            Private = $required
            Key = "$($mapping.name)|$($mapping.current_path)|$output"
        }
    }
}

function Get-AbyssLinks($Current, $Manifest) {
    $record = Join-Within $Current '@abgox.abyss.json'
    $declared = 'link' -in $Manifest.psbase.Keys -or 'link' -in $Manifest.abyss.psbase.Keys
    if (-not [IO.File]::Exists($record)) {
        if ($declared) { throw 'deploy: missing abyss record' }
        return
    }
    try { $state = Read-JsonMap $record }
    catch { throw 'deploy: abyss record scan failed' }

    # Abyss v2 also records installs that use only ordinary Scoop persistence.
    if (-not $declared -and $state.version -is [long] -and $state.version -eq 2 -and
        'links' -notin $state.psbase.Keys) { return }
    if ($state.links -isnot [Collections.IDictionary]) { throw 'deploy: abyss record scan failed' }
    return $state.links
}

function Get-Installation($Mapping, [bool]$Single, $Scopes = @('User', 'Global')) {
    $package = $Mapping.scoop_app
    foreach ($scope in $Scopes) {
        $root = Resolve-PhysicalPath $roots[$scope]
        $parent = Join-Within $root "apps/$package"
        if (-not [IO.Directory]::Exists($parent)) { continue }
        $current = Join-Within $parent 'current'
        if (-not [IO.Directory]::Exists($current)) { continue }
        $prefix = if ([IO.File]::Exists("$current\scoop-manifest.json")) { 'scoop-' } else { '' }
        $manifestPath = Join-Within $current "$($prefix)manifest.json"
        $installPath = Join-Within $current "$($prefix)install.json"
        if (-not [IO.File]::Exists($manifestPath) -or -not [IO.File]::Exists($installPath)) { continue }
        $manifest = Read-JsonMap $manifestPath
        $install = Read-JsonMap $installPath
        if (-not $manifest.version -or -not $install.psbase.Count -or
            ($current -ne "$parent\current" -and [IO.Path]::GetFileName($current) -ne $manifest.version)) {
            throw 'deploy: invalid installation metadata'
        }
        if ($Mapping.Contains('current_path')) {
            $target = Join-Within $current $Mapping.current_path
        } else {
            $persist = Join-Within $root 'persist'
            $links = Get-AbyssLinks $current $manifest
            if ($null -ne $links) {
                try {
                    if (-not $Mapping.target_base) { throw 'empty link target' }
                    $suffix = '\' + $Mapping.target_base.Replace('/', '\').Trim('\')
                    $candidates = foreach ($kind in 'directories', 'files') {
                        foreach ($link in $links[$kind]) {
                            if (-not [IO.Path]::IsPathFullyQualified($link.target)) { throw 'invalid record' }
                            $entry = [IO.Path]::GetFullPath($link.target).TrimEnd('\')
                            if ($entry.EndsWith($suffix, [StringComparison]::OrdinalIgnoreCase)) {
                                @{ Path = $entry; File = $kind -eq 'files' }
                            }
                        }
                    }
                } catch { throw 'deploy: abyss record scan failed' }
                if (-not $candidates) { throw 'deploy: no matching abyss link' }
                if (@($candidates).Count -ne 1) { throw 'deploy: multiple matching abyss links' }
                $target = Resolve-PhysicalPath $candidates.Path
                if ($Single -ne $candidates.File -or -not (Test-Within $persist $target) -or
                    ($Single -and -not [IO.File]::Exists($target)) -or
                    (-not $Single -and -not [IO.Directory]::Exists($target))) {
                    throw 'deploy: missing or out-of-scope abyss target'
                }
            } else {
                $base = Join-Within $persist $package
                if (-not [IO.Directory]::Exists($base)) { throw 'deploy: missing app persist directory' }
                $target = Join-Within $base $Mapping.target_base
            }
        }
        return @{ Scope = $scope; Target = $target; Current = $current }
    }
    throw 'deploy: no valid current installation'
}

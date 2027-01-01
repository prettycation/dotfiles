#Requires -Version 7.0
[CmdletBinding(DefaultParameterSetName = 'File')]
param(
    [Parameter(ParameterSetName = 'File', Mandatory)] [string]$Source,
    [Parameter(ParameterSetName = 'App', Mandatory)] [string]$App,
    [Parameter(ParameterSetName = 'Full', Mandatory)] [switch]$All,
    [switch]$Preview,
    [switch]$Force,
    [Parameter(ParameterSetName = 'File')] [Parameter(ParameterSetName = 'App')] [switch]$RefreshPrivate,
    [Parameter(ParameterSetName = 'File')] [string[]]$KeepLocal,
    [Parameter(ParameterSetName = 'File')] [string[]]$ApplyRepository,
    [string]$Config,
    [string]$Destination
)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/scoop/resolve.ps1"
. "$PSScriptRoot/scoop/io.ps1"
if (Test-Path -LiteralPath "$PSScriptRoot/scoop/merge.ps1") { . "$PSScriptRoot/scoop/merge.ps1" }

function Show-Result($Action, $Reason) {
    if ($Action -eq 'failed') { $script:result = 1 }
    if ($Action -eq 'pending' -and $script:result -eq 0) { $script:result = 2 }
    if ($Preview -or -not $All -or $env:CHEZMOI_SCOOP_VERBOSE -in '1','yes','true','on' -or
        $Action -in 'write','pending','failed') {
        Write-Host "[$appName][$scope] $target - $Action ($Reason)"
    }
}

function Show-DeployError($Failure) {
    if ($Failure.Exception.Message -match '^deploy: (.+)$') {
        $reason = $Matches[1]
        if ($reason -match '^(no valid current|missing app persist|.* paused$|private files require|uninstalled mod|invalid local mod)') {
            Show-Result $(if ($All) { 'skip' } else { 'pending' }) $reason
        } elseif ($reason -match '^(private inputs|merge policy|destination changed|Flow running)') {
            Show-Result 'pending' $reason
        } else { Show-Result 'failed' $reason }
    } else {
        Show-Result 'failed' "invalid data or I/O error at $([IO.Path]::GetFileName($Failure.InvocationInfo.ScriptName)) line $($Failure.InvocationInfo.ScriptLineNumber)"
    }
}

function Invoke-DeployFile($Item, $Mapping, $Install) {
    $target = $Item.Target
    if ($Item.Private -and $scope -ne 'User') { throw 'deploy: private files require a user installation' }
    if ($Item.Policy -and ($Item.Policy -notin 'flow', 'windhawk' -or
        -not (Get-Command "Get-$($Item.Policy)Document" -CommandType Function -ErrorAction Ignore) -or
        -not (Get-Command Merge-SettingsFile -CommandType Function -ErrorAction Ignore))) {
        throw 'deploy: merge policy unavailable'
    }
    if (($KeepLocal -or $ApplyRepository) -and (-not $Item.Policy -or $Item.Private)) {
        throw 'deploy: decisions require a managed settings file'
    }
    $oldHash = if (-not $Item.Policy -and [IO.File]::Exists($target)) { Get-Hash ([IO.File]::ReadAllBytes($target)) }
    $desired = Get-DesiredFile $Item $Mapping $oldHash
    if ($desired.Hit) { Show-Result 'skip' 'cache hit'; return }
    if ($Item.Policy) {
        $mergeInput = Merge-SettingsFile $Item $desired.Bytes $Mapping $Install
        if ($mergeInput) { $desired.Input = Get-TextHash ($desired.Input + $mergeInput) }
        # Merge decisions depend on live groups. Never cache a whole settings file.
        $newHash = $null
    } else {
        $newHash = Get-Hash $desired.Bytes
        if ($oldHash -ceq $newHash) {
            Show-Result 'skip' 'identical'
        } else {
            if (-not $Preview) {
                Assert-Installation $Mapping $Install $Item
                [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($target))
                # Static copies and plain renders must retain Scoop hard links.
                [IO.File]::WriteAllBytes($target, $desired.Bytes)
            }
            Show-Result 'write' $(if ($Item.Template) { 'render' } else { 'copy' })
        }
    }
    if (-not $Preview) {
        if ($Item.Private) { $newHash = Get-FileStamp $target }
        $prior = $cache.entries[$Item.Key]
        if ($prior.input -cne $desired.Input -or $prior.output -cne $newHash) {
            $cache.entries[$Item.Key] = [ordered]@{ input = $desired.Input; output = $newHash }
            $script:cacheDirty = $true
        }
    }
}

function Assert-Installation($Mapping, $Install, $Item) {
    $now = Get-Installation $Mapping $Item.Single
    $path = if ($Item.Single) { $now.Target } else { Join-Within $now.Target $Item.Output }
    if ($now.Scope -ne $Install.Scope -or $now.Current -ne $Install.Current -or $path -ne $Item.Target) {
        throw 'deploy: destination changed during deployment'
    }
}

function Invoke-Deploy {
    $data = ConvertFrom-JsonMap (Invoke-Template '{{ dict "apps" .scoop.apps "deprecated" .deprecated "source" .chezmoi.sourceDir "config" .chezmoi.configFile "personal" (get . "personal") | toJson }}')
    $sourceRoot = Resolve-PhysicalPath $data.source
    $selections = @(Get-SelectedMappings $data)
    $cache = Read-DeployState $cachePath 2
    $baseline = Read-DeployState $baselinePath 1
    $allApps = @($selections.Mapping.name)
    if ($All -and -not $Preview) {
        foreach ($key in @($cache.entries.psbase.Keys)) {
            if (($key -split '\|')[0] -notin $allApps) { $cache.entries.Remove($key); $script:cacheDirty = $true }
        }
    }
    $destinations = @{}
    $plan = [Collections.Generic.List[object]]::new()
    foreach ($selection in $selections) {
        $mapping = $selection.Mapping
        $appName = $mapping.name
        $scope = $target = '-'
        try {
            $files = @(Get-SelectedFiles $selection)
            if (-not $files) { throw 'deploy: excluded or no eligible files' }
            if ($files.Count -ne @($files.Output | Sort-Object -Unique).Count) { throw 'deploy: ambiguous output' }
            if (($App -or $All) -and -not $Preview) {
                foreach ($key in @($cache.entries.psbase.Keys)) {
                    if (($key -split '\|')[0] -eq $appName -and $key -notin $files.Key) {
                        $cache.entries.Remove($key)
                        $script:cacheDirty = $true
                    }
                }
            }
            $install = Get-Installation $mapping $files[0].Single
            $scope = $install.Scope
            foreach ($item in $files) {
                $item.Target = if ($item.Single) { $install.Target } else { Join-Within $install.Target $item.Output }
                if ($destinations.Contains($item.Target)) { throw 'deploy: ambiguous output' }
                $destinations[$item.Target] = $true
            }
            $plan.Add(@{ Mapping = $mapping; Files = $files; Install = $install })
        } catch {
            if ($_.Exception.Message -like 'deploy: ambiguous*' -or ($Source -and $_.Exception.Message -like 'deploy: excluded*')) { throw }
            Show-DeployError $_
        }
    }
    if (($KeepLocal -or $ApplyRepository) -and ($plan.Count -ne 1 -or $plan[0].Files.Count -ne 1)) {
        throw 'deploy: decisions require a single file'
    }
    foreach ($job in $plan) {
        $appName = $job.Mapping.name
        $scope = $job.Install.Scope
        foreach ($item in $job.Files) {
            $target = $item.Target
            try { Invoke-DeployFile $item $job.Mapping $job.Install }
            catch { Show-DeployError $_ }
        }
    }
    if (-not $Preview) {
        if ($script:baselineDirty) { Save-DeployState $baselinePath $baseline }
        if ($script:cacheDirty) { Save-DeployState $cachePath $cache }
    }
}

$script:result = 0
$appName = $scope = $target = '-'
try {
    if (-not ($Source -or $App -or $All)) { throw 'deploy: explicit scope required' }
    $Force = $Force -or $env:CHEZMOI_SCOOP_FORCE -in '1','yes','true','on'
    $roots = [ordered]@{
        User = Get-RootSetting 'SCOOP' "$HOME\scoop"
        Global = Get-RootSetting 'SCOOP_GLOBAL' "$env:ProgramData\scoop"
    }
    $stateRoot = Get-RootSetting 'XDG_STATE_HOME' "$HOME\.local\state"
    $cachePath = "$stateRoot\chezmoi\scoop-deploy-state.json"
    $baselinePath = "$stateRoot\chezmoi\scoop-merge-baselines.json"
    $repo = [IO.Path]::GetFullPath("$PSScriptRoot/../..")
    $chezmoiArgs = @('--source', $repo, '--no-tty', '--refresh-externals=never')
    if ($Config) { $chezmoiArgs += @('--config', $Config) }
    if ($Destination) { $chezmoiArgs += @('--destination', $Destination) }
    # Serialize selection and reads as well as writes so an older editor job cannot
    # commit a stale snapshot after a newer one. No lock file is created for preview.
    $lock = [Threading.Mutex]::new($false, 'Local\chezmoi-scoop-deployment')
    try {
        try { $held = $lock.WaitOne(30000) }
        catch [Threading.AbandonedMutexException] { $held = $true }
        if (-not $held) { throw 'deploy: deployment lock timed out' }
        Invoke-Deploy
    } finally {
        if ($held) { $lock.ReleaseMutex() }
        $lock.Dispose()
    }
} catch { Show-DeployError $_ }
exit $script:result

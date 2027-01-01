param([string]$Root, [string]$Repo, [string]$Suite)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false

function Assert-That([bool]$Condition, [string]$Label) {
    if (-not $Condition) { throw "Failed: $Label" }
    Write-Host "  ok  $Label"
}

function Write-Fixture($Path, [string]$Content, $Encoding = [Text.UTF8Encoding]::new($false)) {
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Path))
    [IO.File]::WriteAllText($Path, $Content, $Encoding)
}

$env:SCOOP = "$Root/user"
$env:SCOOP_GLOBAL = "$Root/global"
$env:XDG_STATE_HOME = "$Root/state"
$env:XDG_CONFIG_HOME = "$Root/config"
$env:XDG_CACHE_HOME = "$Root/cache"
$env:XDG_DATA_HOME = "$Root/data"
$env:LOCALAPPDATA = "$Root/local"
$env:APPDATA = "$Root/roaming"
$env:BW_SESSION = $env:CHEZMOI_SCOOP_FORCE = $env:YASB_CONFIG_HOME = $null
$env:BW_NOINTERACTION = 'true'
$dest = "$Root/dest"
$config = "$Root/test.toml"
foreach ($dir in "$env:SCOOP/apps", "$env:SCOOP_GLOBAL/apps", $dest) {
    [void][IO.Directory]::CreateDirectory($dir)
}
Write-Fixture $config @'
[data]
personal = false
headless = false
ephemeral = true
zshPlugins = []
'@

function Invoke-Chezmoi {
    $result = & chezmoi.exe @cm @args
    if ($LASTEXITCODE) { throw "chezmoi $args failed" }
    $result
}

if ($Suite -ne 'completions') {
    $source = if ($Suite -in 'lazyvim','tacky') { $Repo } else { "$Root/source" }
    if ($source -ne $Repo) { Write-Fixture "$source/.chezmoiroot" 'home' }
    $homeDir = "$source/home"
    [void][IO.Directory]::CreateDirectory($homeDir)
    $cm = @('--source', $source, '--destination', $dest, '--config', $config,
        '--cache', "$Root/cache", '--persistent-state', "$Root/state.boltdb",
        '--no-tty', '--no-pager', '--refresh-externals=never', '--skip-secrets',
        '--color=false', '--use-builtin-diff')
    if ([IO.Path]::GetFullPath((Invoke-Chezmoi source-path)) -ne [IO.Path]::GetFullPath($homeDir)) { throw 'Unexpected source root' }
}
if ($Suite -in 'core','flow','windhawk') { . "$PSScriptRoot/scoop.ps1" }
if ($Suite -in 'lazyvim','tacky') { . "$PSScriptRoot/config.ps1" }
& "$PSScriptRoot/$Suite.ps1"

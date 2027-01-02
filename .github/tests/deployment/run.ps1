#Requires -Version 7.2
[CmdletBinding()]
param([ValidateSet('config','scoop','core','flow','windhawk','lazyvim','tacky','completions','saves','registry','keyboard')]
    [string[]]$Suite = @('config','scoop','completions','saves','registry','keyboard'))

$ErrorActionPreference = 'Stop'
if (-not $IsWindows) { throw 'The deployment tests require Windows.' }
$repo = (Resolve-Path "$PSScriptRoot/../../..").Path
$temp = [IO.Path]::TrimEndingDirectorySeparator((Resolve-Path ([IO.Path]::GetTempPath())).Path)
$selected = switch ($Suite) {
    'config' { 'lazyvim', 'tacky' }
    'scoop'  { 'core', 'flow', 'windhawk' }
    default  { $_ }
}
foreach ($name in ($selected | Select-Object -Unique)) {
    $root = Join-Path $temp "dotfiles-$name-$([guid]::NewGuid())"
    [void][IO.Directory]::CreateDirectory($root)
    try {
        Write-Host "Testing $name"
        # Contain environment changes, fake commands and imported modules in a child.
        & pwsh -NoProfile -NonInteractive -File "$PSScriptRoot/fixture.ps1" $root $repo $name
        if ($LASTEXITCODE) { throw "$name regression failed" }
    } finally {
        $path = (Resolve-Path -LiteralPath $root).Path
        if ($path -eq $root -and (Split-Path -Parent $path) -eq $temp -and
            -not (Get-Item -LiteralPath $path -Force).LinkType) {
            Remove-Item -LiteralPath $path -Recurse -Force
        } else {
            throw "Refusing to clean unexpected fixture path $path"
        }
    }
}

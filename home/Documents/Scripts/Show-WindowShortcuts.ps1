#Requires -Version 7
[CmdletBinding()]
param(
    [Parameter(Mandatory, Position = 0)]
    [ValidateSet('GlazeWM', 'Wiri', 'LeopardWM')]
    [string]$Manager,
    [string]$Guide
)

$ErrorActionPreference = 'Stop'

function Find-CapsLayerPanel {
    $panel = Get-Command CapsLayer-Panel.cmd -CommandType Application -ErrorAction SilentlyContinue
    if ($panel) { return $panel.Source }

    # Older Scoop manifests expose only the tray launcher. Never invoke it here.
    $tray = Get-Command CapsLayer.cmd -CommandType Application -ErrorAction SilentlyContinue
    if (!$tray) { return }
    $dir = Split-Path -Parent $tray.Source
    foreach ($relative in 'CapsLayer-Panel.cmd', '..\apps\prettycation.CapsLayer\current\app\CapsLayer-Panel.cmd') {
        $candidate = Join-Path $dir $relative
        if (Test-Path -LiteralPath $candidate -PathType Leaf) {
            return (Get-Item -LiteralPath $candidate).FullName
        }
    }
}

function Get-ConfigRows {
    $config = if ($Manager -eq 'GlazeWM') {
        if ($env:GLAZEWM_CONFIG_PATH) { $env:GLAZEWM_CONFIG_PATH } else { "$HOME\.glzr\glazewm\config.yaml" }
    } elseif ($env:WIRI_CONFIG) { $env:WIRI_CONFIG }
    elseif ($env:NIRI_CONFIG) { $env:NIRI_CONFIG }
    else { "$env:APPDATA\wiri\config.kdl" }

    # Hidden pwsh may default to the system code page. Nu writes UTF-8.
    $encoding = [Console]::OutputEncoding
    try {
        [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
        $rows = & nu.exe -n --no-std-lib "$PSScriptRoot\Get-WindowShortcuts.nu" $Manager $config
    } finally {
        [Console]::OutputEncoding = $encoding
    }
    if ($LASTEXITCODE -ne 0 -or !$rows) { throw "Cannot read shortcuts from $config" }
    "$Manager`t模式"
    $rows
}

# LeopardWM's helper already has the live bindings and owns its snapshot.
$temporary = $null
try {
    if ($Manager -eq 'LeopardWM') {
        $path = (Get-Item -LiteralPath $Guide -ErrorAction Stop).FullName
    } else {
        $rows = Get-ConfigRows
        $path = $temporary = [IO.Path]::GetTempFileName()
        $rows | Set-Content -LiteralPath $path -Encoding utf8
    }

    $launcher = Find-CapsLayerPanel
    if ($launcher) {
        & $launcher $path
        if ($LASTEXITCODE -eq 0) { return }
    }

    # Keep the same searchable rows available on pre-panel installations.
    $header, $lines = Get-Content -LiteralPath $path -Encoding utf8
    $name, $context = $header -split "`t"
    $lines | ForEach-Object {
        $keys, $action, $note = $_ -split "`t"
        [pscustomobject]@{ '快捷键' = $keys; '操作' = $action; $context = $note }
    } | Out-GridView -Title "$name · 快捷键" -Wait
} catch {
    # The managers run pwsh hidden, so stderr alone would leave a dead hotkey.
    (New-Object -ComObject WScript.Shell).Popup($_.Exception.Message, 10, "$Manager · 快捷键", 48) | Out-Null
    exit 1
} finally {
    if ($temporary) { Remove-Item -LiteralPath $temporary -ErrorAction SilentlyContinue }
}

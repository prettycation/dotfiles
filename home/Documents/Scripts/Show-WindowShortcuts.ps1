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

    # Scoop can expose only the tray launcher on PATH. Never invoke it here.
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

try {
    if ($Manager -eq 'LeopardWM') {
        # The helper owns this live snapshot and deletes it when we return.
        $path = (Get-Item -LiteralPath $Guide -ErrorAction Stop).FullName
    } else {
        $path = Join-Path $env:LOCALAPPDATA "WindowShortcuts\$Manager.tsv"
        if (!(Test-Path -LiteralPath $path -PathType Leaf)) {
            throw "未找到 $Manager 快捷键表。`n请确认已安装 Nushell，且能运行 nu --version。`n然后运行 chezmoi apply 生成快捷键表。"
        }
    }

    $launcher = Find-CapsLayerPanel
    if (!$launcher) { throw '未找到 CapsLayer-Panel.cmd。请安装或更新 CapsLayer。' }
    & $launcher $path
    if ($LASTEXITCODE -ne 0) { throw "CapsLayer 无法打开快捷键表 $path（退出码 $LASTEXITCODE）。" }
} catch {
    # The managers run pwsh hidden, so stderr alone would leave a dead hotkey.
    (New-Object -ComObject WScript.Shell).Popup($_.Exception.Message, 10, "$Manager · 快捷键", 48) | Out-Null
    exit 1
}

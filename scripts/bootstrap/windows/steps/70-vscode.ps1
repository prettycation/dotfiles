param(
  [Parameter(Mandatory = $true)]
  $Context
)

$ErrorActionPreference = "Stop"

Write-Step "Installing VS Code Extensions"

# 只要 code 命令可用就安装清单中的扩展，VS Code 本体可以由 Scoop 或其他方式安装。

if (-not (Test-CommandExists "code"))
{
  Write-Host "  VS Code CLI (code) is not available; skipping extension install." -ForegroundColor DarkGray
  Write-OK "VS Code step skipped"
  return
}

$extensionScript = Join-Path $Context.BootstrapRoot "tasks\install-vscode-extensions.ps1"

if (-not (Test-Path $extensionScript))
{
  throw "VS Code extension script not found: $extensionScript"
}

Write-Host "  Using extension script: $extensionScript" -ForegroundColor Gray

try
{
  & $extensionScript
  Write-OK "VS Code extensions processed"
} catch
{
  throw "VS Code extension installation failed: $_"
}

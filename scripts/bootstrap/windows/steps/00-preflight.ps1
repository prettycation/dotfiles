param(
  [Parameter(Mandatory = $true)]
  $Context
)

$ErrorActionPreference = "Stop"

Write-Step "Preflight Checks"

# 1) 基础路径检查
if ([string]::IsNullOrWhiteSpace($Context.BootstrapRoot) -or -not (Test-Path $Context.BootstrapRoot))
{
  throw "BootstrapRoot is invalid: '$($Context.BootstrapRoot)'"
}

if ([string]::IsNullOrWhiteSpace($Context.RepoRoot) -or -not (Test-Path $Context.RepoRoot))
{
  throw "RepoRoot is invalid: '$($Context.RepoRoot)'"
}

Write-OK "Bootstrap root: $($Context.BootstrapRoot)"
Write-OK "Repo root: $($Context.RepoRoot)"

# 2) Manifest 检查
if ($null -eq $Context.WindowsPackages)
{
  throw "WindowsPackages manifest was not loaded into the bootstrap context."
}

if ($null -eq $Context.WindowsRuntimes)
{
  throw "WindowsRuntimes manifest was not loaded into the bootstrap context."
}

Write-OK "windows.packages.json loaded"
Write-OK "windows.runtimes.json loaded"

# 3) 检查 manifest 中是否有 scoopGroups 字段
Assert-ManifestHasScoopGroups -WindowsPackages $Context.WindowsPackages
Write-OK "Manifest uses scoopGroups structure"

# 4) 执行策略检查（这里只提示，不在本步骤里修改）
try
{
  $effectivePolicy = Get-ExecutionPolicy
  Write-Host "  Effective execution policy: $effectivePolicy" -ForegroundColor DarkGray
} catch
{
  Write-Warn "Could not read current execution policy."
}

# 5) Scoop 可用性检查
if (-not (Test-CommandExists "scoop"))
{
  throw @"
Scoop is not available on PATH.

Bootstrap now assumes Scoop is already installed and working.
Please install Scoop manually first, then re-run bootstrap.

Suggested manual checks:
  scoop --version
  scoop bucket list
"@
}

Write-OK "Scoop is available"

# 6) 运行 scoop --version 检查本地命令
try
{
  scoop --version *> $null
  Write-OK "Scoop command is functional"
} catch
{
  Write-Warn "Scoop failed its version check."
  throw "Scoop exists on PATH but failed to run correctly: $_"
}

# 7) Git 仅做提示，不强制
if (Test-CommandExists "git")
{
  Write-OK "Git is available"
} else
{
  Write-Warn "Git is not currently available on PATH."
  Write-Warn "Scoop may need Git to add buckets before the required packages are installed."
}

# 8) PowerShell 版本提示
$currentPSEdition= $PSVersionTable.PSEdition
$currentPSVersion = $PSVersionTable.PSVersion.ToString()
Write-Host "  Current PowerShell: $currentPSEdition $currentPSVersion" -ForegroundColor DarkGray

if (-not (Test-CommandExists "pwsh"))
{
  Write-Warn "The pwsh command is not available on PATH."
  Write-Warn "Use PowerShell 7 and make sure pwsh is on PATH for the completions step."
} else
{
  Write-OK "pwsh is already available"
}

# 9) 查询 chezmoi 源路径和 bw 命令可用性，不执行初始化或登录
if (Test-CommandExists "chezmoi")
{
  $chezmoiSource = Get-ChezmoiSourcePath
  if ([string]::IsNullOrWhiteSpace($chezmoiSource))
  {
    Write-Host "  Could not determine the chezmoi source path." -ForegroundColor DarkGray
  } else
  {
    Write-Host "  chezmoi source: $chezmoiSource" -ForegroundColor DarkGray
  }
} else
{
  Write-Host "  chezmoi is unavailable. Select the default shell-workflow-cli group to install it." -ForegroundColor DarkGray
}

if (Test-CommandExists "bw")
{
  Write-Host "  Bitwarden CLI (bw) is already available." -ForegroundColor DarkGray
} else
{
  Write-Host "  Bitwarden CLI (bw) is unavailable. Select the optional security-cli group to install it." -ForegroundColor DarkGray
}

Write-OK "Preflight checks passed"

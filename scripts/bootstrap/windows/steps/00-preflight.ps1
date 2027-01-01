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

# 6) 即使从 ZIP 解压也需要 Git，先检查再写入 XDG 变量或配置 Scoop。
$gitHelp = "Install Git in a non-admin shell with 'scoop install git', then reopen pwsh as Administrator and check 'git --version'."
if (-not (Test-CommandExists "git"))
{
  throw "Git is required on PATH for Scoop buckets. $gitHelp"
}

try
{
  git --version *> $null
  if (-not $? -or $LASTEXITCODE -ne 0) { throw "git --version failed." }
} catch
{
  throw "Git failed its version check. $gitHelp"
}
Write-OK "Git is available"

scoop --version *> $null
if (-not $? -or $LASTEXITCODE -ne 0)
{
  throw "Scoop failed its version check. Verify 'scoop --version' in this shell before retrying."
}
Write-OK "Scoop command is functional"

# 7) 核对声明和本机已有的 bucket，避免在改动环境后才发现来源冲突。
. "$PSScriptRoot/../scoop-sources.ps1"
$null = Get-BootstrapScoopState $Context.WindowsPackages
Write-OK "Scoop package declarations and existing bucket sources checked"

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

#Requires -RunAsAdministrator
<#
.SYNOPSIS
    Windows developer environment bootstrap entrypoint.
.DESCRIPTION
    Install Scoop, Git and PowerShell 7 first. The bootstrap sets XDG paths for
    the user and current process, configures Scoop, adds buckets, and installs required
    and selected package groups. If YASB Dev is installed and its configuration
    directory is missing or empty, it also installs Glazelia.

    You can skip mise, Cargo packages, PowerShell completions and VS Code
    extensions independently. After bootstrap, initialize chezmoi in a non-admin
    PowerShell 7 session and review chezmoi diff before applying the dotfiles,
    including the PowerShell profile.
.NOTES
    Run from the repository root in an elevated PowerShell 7 session.
      Set-ExecutionPolicy Bypass -Scope Process -Force
      .\scripts\bootstrap\windows\bootstrap.ps1
#>

param(
  # Skip the VS Code extensions step.
  [switch]$SkipVSCode,

  # Skip the mise config/runtime step.
  [switch]$SkipMise,

  # Skip the cargo packages step.
  [switch]$SkipCargo,

  # Skip the PowerShell completions step.
  [switch]$SkipPSCompletions,

  # Optional hint shown in the final manual chezmoi steps.
  [string]$ChezmoiRepo = "",

  # Reserved for later optional Dev Drive step.
  [string]$DevDrive = ""
)

$ErrorActionPreference = "Stop"

# Windows PowerShell 5.1 cannot read the manifests with ConvertFrom-Json -Depth.
if ($PSVersionTable.PSVersion.Major -lt 7)
{
  throw "PowerShell 7 is required. Install it with 'scoop install pwsh' in a non-admin shell, then run bootstrap in pwsh as Administrator."
}

# Load shared helpers used by all steps.
Import-Module (Join-Path $PSScriptRoot "bootstrap.common.psm1") -Force

# Share repository paths and loaded manifests across steps.
$context = New-BootstrapContext `
  -BootstrapRoot $PSScriptRoot `
  -ChezmoiRepo $ChezmoiRepo `
  -DevDrive $DevDrive `
  -SkipChezmoi $true

# Preconditions that should fail fast before any side effects happen.
Assert-RunningAsAdministrator

# Manifests are relative to the repo root. Steps are relative to this script.
$repoRoot = $context.RepoRoot

# Load these three manifests even for skipped steps. The VS Code task reads its own.
$context.WindowsPackages = Get-ManifestJson `
  -RepoRoot $repoRoot `
  -RelativePath "manifests\windows.packages.json"

$context.WindowsRuntimes = Get-ManifestJson `
  -RepoRoot $repoRoot `
  -RelativePath "manifests\windows.runtimes.json"

$context.CargoPackages = Get-ManifestJson `
  -RepoRoot $repoRoot `
  -RelativePath "manifests\cargo.packages.json"

# The Scoop steps require a scoopGroups field.
Assert-ManifestHasScoopGroups -WindowsPackages $context.WindowsPackages

# Ordered execution plan.
# Each step receives the same Context object.
$steps = @(
  "steps\00-preflight.ps1",
  "steps\05-xdg-env.ps1",
  "steps\10-scoop-core.ps1",
  "steps\15-bootstrap-required.ps1",
  "steps\20-scoop-groups.ps1",
  "steps\25-glazelia.ps1"
)

if (-not $SkipMise)
{
  $steps += "steps\40-mise.ps1"
}

if (-not $SkipCargo)
{
  $steps += "steps\50-cargo-packages.ps1"
}

if (-not $SkipPSCompletions)
{
  $steps += "steps\60-pscompletions.ps1"
}

if (-not $SkipVSCode)
{
  $steps += "steps\70-vscode.ps1"
}

foreach ($relativeStep in $steps)
{
  $stepPath = Join-Path $PSScriptRoot $relativeStep

  if (-not (Test-Path $stepPath))
  {
    throw "Bootstrap step not found: $stepPath"
  }

  try
  {
    & $stepPath -Context $context
  } catch
  {
    $msg = $_.Exception.Message
    $stack = $_.ScriptStackTrace
    throw "Bootstrap step failed: $relativeStep`n$msg`n$stack"
  }
}

# Final summary.
Write-Host "`n============================================================" -ForegroundColor Green
Write-Host "  ✓  Bootstrap completed" -ForegroundColor Green
Write-Host "============================================================" -ForegroundColor Green

# Surface manual next steps instead of auto-running chezmoi.
Write-Host ""
Write-Host (Get-ManualChezmoiNextSteps -RepoHint $ChezmoiRepo) -ForegroundColor White

if ($SkipMise)
{
  Write-Warn "mise step was skipped."
}

if ($SkipCargo)
{
  Write-Warn "cargo step was skipped."
}

if ($SkipPSCompletions)
{
  Write-Warn "PowerShell completions step was skipped."
}

if ($SkipVSCode)
{
  Write-Warn "VS Code extensions step was skipped."
}

# Step 60 passes the manifest entries directly. Standalone use accepts a path.
param(
  [string]$Manifest = "$PSScriptRoot/../../../../manifests/windows.packages.json",
  [object[]]$Completions,
  [switch]$Force,
  [switch]$DryRun
)

Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$readerPath = Join-Path $PSScriptRoot '../../../windows/pscompletions.ps1'
. $readerPath

# PSCompletions reads dynamic properties that may be absent under StrictMode.
# Pass arguments as data so aliases with spaces or quotes stay one argument.
function Invoke-CleanPwsh([string[]]$Words)
{
  $output = & pwsh -NoLogo -NoProfile -NonInteractive -Command {
    param($Reader, $CommandWords)

    Set-StrictMode -Off
    $ErrorActionPreference = 'Stop'
    Import-Module PSCompletions -ErrorAction Stop
    if ($CommandWords[0] -eq 'list')
    {
      . $Reader
      Get-PscInventory
      return
    }

    $global:LASTEXITCODE = 0
    psc @CommandWords | Out-Host
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
  } -Args $readerPath, $Words

  if ($LASTEXITCODE -ne 0)
  {
    throw "psc $Words failed with exit code $LASTEXITCODE."
  }
  if ($Words[0] -eq 'list')
  {
    if ($output.Modern -isnot [bool] -or $null -eq $output.Items)
    {
      throw 'Could not read the installed PowerShell completions.'
    }
    return $output
  }
}

function Add-PSCompletion($Item, $Inventory)
{
  $name = $Item.completion
  $aliases = @($Item.alias)
  $existing = $Inventory.Items | Where-Object completion -EQ $name

  if (-not $Inventory.Modern)
  {
    if ($aliases.Count -gt 1) { throw 'Multiple aliases require PSCompletions 8 or later.' }
    if ($existing -and -not $Force) { return $false }
    $words = @('add', $name)
    if ($aliases[0] -cne $name) { $words += $aliases[0] }
    Invoke-CleanPwsh $words
    return $true
  }

  $changed = $false
  if (-not $existing -or $Force)
  {
    Invoke-CleanPwsh @('add', $name)
    # The library supplies defaults on add. Only add aliases that are still missing.
    $existing = (Invoke-CleanPwsh @('list')).Items | Where-Object completion -EQ $name
    if (-not $existing) { throw "psc add did not install $name." }
    $changed = $true
  }
  $missing = @($aliases | Where-Object { $existing.alias -cnotcontains $_ })
  if (-not $missing.Count) { return $changed }
  foreach ($alias in $missing)
  {
    Invoke-CleanPwsh @('alias', 'add', $name, $alias)
  }

  # Module initialization can reset the exit code after a failed settings write.
  $saved = (Invoke-CleanPwsh @('list')).Items | Where-Object completion -EQ $name
  foreach ($alias in $aliases)
  {
    if ($saved.alias -cnotcontains $alias) { throw "psc did not save all requested aliases for $name." }
  }
  return $true
}

if (-not $PSBoundParameters.ContainsKey('Completions'))
{
  $Completions = (Get-Content -LiteralPath $Manifest -Raw | ConvertFrom-Json -Depth 50).powershellCompletions
}

$items = @(ConvertTo-PscEntries $Completions -Manifest | Sort-Object completion)
if (-not $items.Count)
{
  Write-Warning 'No PowerShell completions declared.'
  return
}

if ($DryRun)
{
  foreach ($item in $items)
  {
    Write-Host "DRY-RUN: ensure $($item.completion) with aliases $($item.alias -join ', ')"
  }
  return
}

$inventory = Invoke-CleanPwsh @('list')
$failed = @()
$changed = 0
foreach ($item in $items)
{
  try
  {
    if (Add-PSCompletion $item $inventory)
    {
      $changed++
      Write-Host "Updated $($item.completion)"
    }
  }
  catch
  {
    $failed += $item.completion
    Write-Warning "Failed to add $($item.completion): $($_.Exception.Message)"
  }
}

if ($failed.Count) { throw "Failed to restore PowerShell completions: $($failed -join ', ')" }
Write-Host "Updated $changed completion(s), skipped $($items.Count - $changed) already present."

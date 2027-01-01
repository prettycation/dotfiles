param(
  [Parameter(Mandatory = $true)]
  $Context
)

$ErrorActionPreference = "Stop"

Write-Step "Configuring Scoop"

# 先重新核对来源，再写入配置。main 也必须指向 ScoopInstaller/Main。
. "$PSScriptRoot/../scoop-sources.ps1"
$state = Get-BootstrapScoopState $Context.WindowsPackages

$scoopSettings = [ordered]@{
  "aria2-enabled"                   = $false
  "aria2-max-connection-per-server" = "4"
  "aria2-split"                     = "4"
  "aria2-min-split-size"            = "4M"
  "aria2-retry-wait"                = "3"
  "scoop_repo"                      = "https://github.com/ScoopInstaller/Scoop"
  "scoop_branch"                    = "master"
  "abgox-abyss-bucket-name"          = "abyss"
  "abgox-abyss-app-shortcuts-action" = "1"
  "abgox-abyss-app-uninstall-action" = "1"
  "ignore_running_processes"        = $true
  "show_manifest"                   = $true
  "update_nightly"                  = $true
}

foreach ($setting in $scoopSettings.GetEnumerator())
{
  $currentValue = scoop config $setting.Key 6>$null
  if (-not $? -or $LASTEXITCODE -ne 0)
  {
    throw "Failed to read Scoop setting '$($setting.Key)'."
  }
  if ([string]$currentValue -ceq [string]$setting.Value)
  {
    continue
  }

  scoop config $setting.Key ([string]$setting.Value) 6>$null | Out-Null
  if (-not $? -or $LASTEXITCODE -ne 0)
  {
    throw "Failed to write Scoop setting '$($setting.Key)'."
  }
}
Write-OK "Scoop settings applied"

Write-Step "Configuring Scoop Buckets"

foreach ($bucket in $state.Sources.GetEnumerator())
{
  $name = $bucket.Key
  if ($state.Installed.ContainsKey($name))
  {
    Write-OK "Bucket already verified: $name"
    continue
  }

  Write-Host "  Adding bucket: $name" -ForegroundColor Gray
  scoop bucket add $name $bucket.Value | Out-Null
  if (-not $? -or $LASTEXITCODE -ne 0)
  {
    throw "Failed to add Scoop bucket '$name'. Check 'scoop bucket list' before retrying."
  }
  $state.Installed = Get-InstalledScoopBuckets $state.Sources
  if (-not $state.Installed.ContainsKey($name))
  {
    throw "Scoop did not register bucket '$name'."
  }
  Write-OK "Bucket verified: $name"
}

Write-OK "Scoop bucket configuration complete"

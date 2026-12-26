param(
  [Parameter(Mandatory = $true)]
  $Context
)

$ErrorActionPreference = "Stop"

$yasbPrefix = (& scoop prefix AmN.yasb.Dev 2>$null | Out-String).Trim()
if (-not $yasbPrefix)
{
  return
}

$yasbc = Join-Path $yasbPrefix "app\yasbc.exe"
if (-not (Test-Path -LiteralPath $yasbc -PathType Leaf))
{
  throw "YASB Dev is installed but yasbc.exe was not found: $yasbc"
}

$configDir = (& $yasbc --config | Out-String).Trim()
if ($LASTEXITCODE -ne 0 -or -not $configDir)
{
  throw "Could not locate the YASB Dev configuration directory."
}

if ((Test-Path -LiteralPath $configDir) -and
    (Get-ChildItem -LiteralPath $configDir -Force | Select-Object -First 1))
{
  return
}

Write-Step "Installing Glazelia for YASB Dev"
& $yasbc addons install https://github.com/prettycation/glazelia
if ($LASTEXITCODE -ne 0)
{
  throw "Glazelia installation failed (yasbc exit code $LASTEXITCODE)."
}

#Requires -Version 7
# Read-only comparison against the generated manifest. No bucket or package changes.
param([string]$Manifest = "$PSScriptRoot/../../manifests/windows.packages.json")

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../bootstrap/windows/scoop-sources.ps1"

$declared = Get-Content -LiteralPath $Manifest -Raw | ConvertFrom-Json -Depth 30 -NoEnumerate
$sources = Get-ScoopSources $declared.scoopBuckets
$expected = @(Get-ScoopPackageKeys $declared $sources)

$global:LASTEXITCODE = 0
$raw = scoop export
if (-not $? -or $LASTEXITCODE -ne 0) { throw 'scoop export failed.' }
$inventory = ($raw -join [Environment]::NewLine) | ConvertFrom-Json -Depth 30 -NoEnumerate
if ($inventory -isnot [System.Management.Automation.PSCustomObject] -or $inventory.apps -isnot [array]) {
    throw 'Expected an apps array from scoop export.'
}
$null = Get-ScoopBucketInventory $inventory.buckets $sources
$installed = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
foreach ($app in $inventory.apps) {
    if ($app.Name -isnot [string] -or $app.Name -notmatch '^[a-z0-9][a-z0-9._+-]*\z' -or
        $app.Source -isnot [string] -or [string]::IsNullOrWhiteSpace($app.Source)) {
        throw 'Invalid package name or source in scoop export.'
    }
    $key = "$($app.Source)/$($app.Name)"
    [void]$installed.Add($key)
}

foreach ($key in $expected) {
    if (-not $installed.Remove($key)) { [pscustomobject]@{ Status = 'Missing locally'; Package = $key } }
}
foreach ($key in $installed | Sort-Object) {
    [pscustomobject]@{ Status = 'Local only'; Package = $key }
}

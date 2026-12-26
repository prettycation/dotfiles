$ErrorActionPreference = 'Stop'

$repo = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$source = Join-Path $repo 'scripts/bootstrap/windows'
Get-ChildItem -LiteralPath $source -Recurse -File -Include '*.ps1', '*.psm1' | ForEach-Object {
    $tokens = $null
    $parseErrors = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile($_.FullName, [ref]$tokens, [ref]$parseErrors)
    if ($parseErrors) {
        throw ($parseErrors | Out-String)
    }
}

$tempRoot = (Resolve-Path ([IO.Path]::GetTempPath())).Path
$fixture = Join-Path $tempRoot "bootstrap-ci-$([guid]::NewGuid())"
try {
    $bootstrap = Join-Path $fixture 'scripts/bootstrap/windows'
    $steps = Join-Path $bootstrap 'steps'
    [void][IO.Directory]::CreateDirectory($steps)
    Copy-Item -LiteralPath (Join-Path $repo 'manifests') -Destination $fixture -Recurse
    Copy-Item -LiteralPath (Join-Path $source 'bootstrap.common.psm1') -Destination $bootstrap

    # Run the real orchestrator and manifest checks with the machine-changing steps stubbed.
    $entry = Join-Path $bootstrap 'bootstrap.ps1'
    Get-Content -LiteralPath (Join-Path $source 'bootstrap.ps1') |
        Where-Object { $_ -notin '#Requires -RunAsAdministrator', 'Assert-RunningAsAdministrator' } |
        Set-Content -LiteralPath $entry
    Get-ChildItem -LiteralPath (Join-Path $source 'steps') -Filter '*.ps1' | ForEach-Object {
        Set-Content -LiteralPath (Join-Path $steps $_.Name) -Value @'
param($Context)
Add-Content -LiteralPath $env:BOOTSTRAP_CI_TRACE -Value $MyInvocation.MyCommand.Name
'@
    }
    Copy-Item -LiteralPath (Join-Path $source 'steps/25-glazelia.ps1') -Destination $steps -Force

    $env:BOOTSTRAP_CI_TRACE = Join-Path $fixture 'steps.log'
    $env:BOOTSTRAP_CI_CONFIG = Join-Path $fixture 'yasb-config'
    $env:BOOTSTRAP_CI_SCOOP_PREFIX = ''
    function scoop {
        if ("$args" -ne 'prefix AmN.yasb.Dev') { throw "Unexpected Scoop command: $args" }
        if ($env:BOOTSTRAP_CI_SCOOP_PREFIX) { $env:BOOTSTRAP_CI_SCOOP_PREFIX }
    }

    $baseSteps = @('00-preflight.ps1', '05-xdg-env.ps1', '10-scoop-core.ps1', '15-bootstrap-required.ps1', '20-scoop-groups.ps1')
    & $entry -SkipMise -SkipCargo -SkipPSCompletions -SkipVSCode
    if ((Get-Content -LiteralPath $env:BOOTSTRAP_CI_TRACE) -join ',' -ne ($baseSteps -join ',')) {
        throw 'Unexpected bootstrap step order with optional steps disabled.'
    }

    $env:BOOTSTRAP_CI_SCOOP_PREFIX = Join-Path $fixture 'AmN.yasb.Dev/current'
    $appFolder = Join-Path $env:BOOTSTRAP_CI_SCOOP_PREFIX 'app'
    [void][IO.Directory]::CreateDirectory($appFolder)
    $compiler = Join-Path $fixture 'build-yasbc-fixture.ps1'
    Set-Content -LiteralPath $compiler -Value @'
param([string]$OutputPath)
$ErrorActionPreference = 'Stop'
Add-Type -OutputAssembly $OutputPath -OutputType ConsoleApplication -TypeDefinition @"
using System;
using System.IO;
public class YasbcFixture {
    public static int Main(string[] args) {
        if (args.Length == 1 && args[0] == "--config") {
            Console.WriteLine(Environment.GetEnvironmentVariable("BOOTSTRAP_CI_CONFIG"));
            return 0;
        }
        if (String.Join(" ", args) != "addons install https://github.com/prettycation/glazelia") return 2;
        File.AppendAllText(Environment.GetEnvironmentVariable("BOOTSTRAP_CI_TRACE"), "Glazelia" + Environment.NewLine);
        return 0;
    }
}
"@
'@
    & powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $compiler (Join-Path $appFolder 'yasbc.exe')
    if ($LASTEXITCODE -ne 0) { throw 'Could not compile the yasbc test executable.' }

    Clear-Content -LiteralPath $env:BOOTSTRAP_CI_TRACE
    & $entry
    $allSteps = $baseSteps + @('Glazelia', '40-mise.ps1', '50-cargo-packages.ps1', '60-pscompletions.ps1', '70-vscode.ps1')
    if ((Get-Content -LiteralPath $env:BOOTSTRAP_CI_TRACE) -join ',' -ne ($allSteps -join ',')) {
        throw 'Glazelia did not run after the Scoop groups or the optional steps ran out of order.'
    }

    [void][IO.Directory]::CreateDirectory($env:BOOTSTRAP_CI_CONFIG)
    $existingConfig = Join-Path $env:BOOTSTRAP_CI_CONFIG 'config.yaml'
    Set-Content -LiteralPath $existingConfig -Value 'existing config'
    Clear-Content -LiteralPath $env:BOOTSTRAP_CI_TRACE
    & $entry -SkipMise -SkipCargo -SkipPSCompletions -SkipVSCode
    if ((Get-Content -LiteralPath $env:BOOTSTRAP_CI_TRACE) -join ',' -ne ($baseSteps -join ',') -or
        (Get-Content -LiteralPath $existingConfig -Raw).Trim() -ne 'existing config') {
        throw 'Bootstrap did not preserve the existing YASB configuration.'
    }
    Write-Host 'Windows bootstrap syntax, step order, optional steps, and Glazelia installation checks passed.'
} finally {
    if (Test-Path -LiteralPath $fixture) {
        $resolvedFixture = (Resolve-Path -LiteralPath $fixture).Path
        if ($resolvedFixture -eq $fixture -and (Split-Path -Parent $resolvedFixture) -eq $tempRoot) {
            Remove-Item -LiteralPath $resolvedFixture -Recurse -Force
        }
    }
}

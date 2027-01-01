$deploy = "$source/scripts/windows/deploy-scoop.ps1"
[void][IO.Directory]::CreateDirectory("$source/scripts")
Copy-Item "$Repo/scripts/windows" "$source/scripts" -Recurse
$apps = "$env:SCOOP/apps"
$persist = "$env:SCOOP/persist"
$cacheFile = "$env:XDG_STATE_HOME/chezmoi/scoop-deploy-state.json"
$baselineFile = "$env:XDG_STATE_HOME/chezmoi/scoop-merge-baselines.json"
$mod = 'windows-11-taskbar-styler'
$wind = @{ name='wind'; scoop_app='wind'; source_base='wind'; target_base='Mods'
    target_encoding='utf-16-bom'; merge=@{'*.ini'='windhawk'}; remove_settings=@{} }
$mapping = @{
    deprecated = @{scoop=@(); paths=@{all=@(); windows=@()}}
    scoop = @{apps=@(
        @{name='plain'; scoop_app='plain'; source_base='plain'; target_base='cfg'
          target_encoding='utf-8'; excludes=@('ignored'); template_dependencies=@('.chezmoitemplates/shared')}
        @{name='InputTip'; scoop_app='tip'; source_base='tip.ini.tmpl'; target_base='tip.ini'; target_encoding='utf-16-bom'}
        @{name='flow'; scoop_app='flow'; source_base='flow'; target_base='cfg'; target_encoding='utf-8'
          merge=@{'Settings/*.json'='flow'}}
        $wind
    )}
}
function Save-Mapping {
    Write-Fixture "$homeDir/.chezmoidata/apps.json" ($mapping | ConvertTo-Json -Depth 12)
}
function New-Installation($Name, $Scope = $env:SCOOP) {
    Write-Fixture "$Scope/apps/$Name/current/manifest.json" '{"version":"1"}'
    Write-Fixture "$Scope/apps/$Name/current/install.json" '{"bucket":"fixture"}'
    [void][IO.Directory]::CreateDirectory("$Scope/persist/$Name")
}
function Get-Process($Name) {
    if ($Name -ne 'Flow.Launcher') { throw "Unexpected process lookup $Name" }
    if ($flowRunning) { 'Flow.Launcher' }
}
function Test-Deploy($Options, $Code = 0, $Pattern = '.') {
    $log = (& $deploy -Config $config -Destination $dest @Options *>&1 | Out-String)
    if ($LASTEXITCODE -ne $Code -or $log -notmatch $Pattern) {
        throw "Expected exit $Code and /$Pattern/ for $($Options | ConvertTo-Json -Compress), got $LASTEXITCODE $log"
    }
}

if ($Suite -eq 'windhawk') { $mapping.scoop.apps = @($wind) }
if ($Suite -eq 'flow') { $mapping.scoop.apps = @($mapping.scoop.apps[2]) }
Save-Mapping
$flowFile = "$homeDir/flow/Settings/Settings.json"
$modFile = "$homeDir/wind/$mod.ini.tmpl"
Write-Fixture $flowFile '{"Theme":"one","CommandHistory":["repo"]}'
Write-Fixture $modFile '[Mod]'

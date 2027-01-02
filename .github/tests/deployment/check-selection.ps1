$ErrorActionPreference = 'Stop'
function Assert-Selection([string[]]$Paths, [string]$Expected) {
    $actual = (& "$PSScriptRoot/select.ps1" -Paths $Paths) -join ','
    if ($actual -cne $Expected) { throw "Selected [$actual] for [$Paths], expected [$Expected]" }
}

$apps = 'home/.chezmoitemplates/windows/windows-apps'
Assert-Selection @('scripts/bootstrap/linux/setup.sh','home/dot_config/waybar/config','doc/chezmoi.md') ''
Assert-Selection "$apps/flow-launcher/Settings/Settings.json.tmpl" 'flow'
Assert-Selection 'scripts/windows/scoop/flow.ps1' 'flow'
Assert-Selection "$apps/windhawk/Engine/Mods/mod.ini.tmpl" 'windhawk'
Assert-Selection 'scripts/windows/scoop/merge.ps1' 'flow,windhawk'
if ((& "$PSScriptRoot/select.ps1" -Paths 'home/.chezmoitemplates/windows/registry/rytunex.yaml') -notcontains 'registry') {
    throw 'RyTuneX catalog changes must trigger registry tests'
}
Assert-Selection 'assets/RyTuneX/RyTuneX_Backup.reg' 'registry'
Assert-Selection 'home/.chezmoiscripts/windows/registry/run_onchange_after_registry-user.ps1.tmpl' 'registry'
Assert-Selection 'home/.chezmoiscripts/windows/registry/run_onchange_after_enable-client-animations.ps1.tmpl' 'registry'
Assert-Selection 'home/.chezmoiscripts/windows/deploy/run_after_deploy-scoop.ps1.tmpl' 'core,flow,windhawk'
Assert-Selection 'scripts/windows/scoop/io.ps1' 'core,flow,windhawk'
Assert-Selection @('home/dot_config/tacky-borders/config.yaml.tmpl','home/dot_config/nvim/lazyvim.json.tmpl') 'lazyvim,tacky'
Assert-Selection @("$apps/chezmoi-save.lua.tmpl",'.github/tests/deployment/saves.lua') 'saves'
Assert-Selection 'scripts/bootstrap/windows/tasks/add-pscompletions.ps1' 'completions'
Assert-Selection '.github/tests/deployment/fixture.ps1' 'core,flow,windhawk,lazyvim,tacky,completions,saves,registry'
Assert-Selection 'home/.chezmoitemplates/windows/registry/values.ps1' 'registry'
Assert-Selection 'home/.chezmoitemplates/windows/services/rytunex.ps1' 'registry'
Assert-Selection 'home/.chezmoitemplates/windows/services/maintenance.ps1' 'registry'
Assert-Selection 'home/.chezmoitemplates/windows/scheduled-tasks/rytunex.ps1' 'registry'
Assert-Selection 'home/.chezmoiscripts/windows/maintenance/run_onchange_after_rytunex.ps1.tmpl' 'registry'
Assert-Selection 'scripts/windows/registry/restore-rytunex-maintenance.ps1' 'registry'

# Return only suite names. PRs compare the checked-out merge with its base,
# so unrelated changes already on the target branch are excluded.
[CmdletBinding(DefaultParameterSetName='Git')]
param(
    [Parameter(ParameterSetName='Git')][string]$Base,
    [Parameter(Mandatory,ParameterSetName='Paths')][AllowEmptyCollection()][string[]]$Paths
)
$ErrorActionPreference = 'Stop'
$all = 'core','flow','windhawk','lazyvim','tacky','completions','saves','registry'
if ($PSCmdlet.ParameterSetName -eq 'Git') {
    if (!$Base -or $Base -match '^0+$') { return $all }
    if ($Base -notmatch '^[0-9a-f]{40}$') { throw 'Expected a full base commit SHA' }
    $PSNativeCommandUseErrorActionPreference = $false
    git cat-file -e "$Base^{commit}" 2>$null
    if ($LASTEXITCODE) { return $all }
    # Include both paths of renames, and preserve whitespace in filenames.
    $changed = git diff --name-only --no-renames -z $Base HEAD --
    if ($LASTEXITCODE) { throw 'Cannot detect deployment changes' }
    $Paths = ($changed -join [Environment]::NewLine).Split([char]0)
}

$scoop = 'core','flow','windhawk'
$selected = switch -Wildcard ($Paths) {
    '.github/workflows/deployment.yml' { $all }
    '.github/tests/deployment/README.md' { continue }
    '.github/tests/deployment/scoop.ps1' { $scoop; continue }
    '.github/tests/deployment/config.ps1' { 'lazyvim','tacky'; continue }
    '.github/tests/deployment/*' {
        $name = [IO.Path]::GetFileNameWithoutExtension($_)
        if ($name -in $all) { $name } else { $all }
    }
    'home/.chezmoiscripts/windows/*registry-*' { 'registry' }
    'home/.chezmoiscripts/windows/*enable-client-animations*' { 'registry' }
    'home/.chezmoitemplates/windows/registry/*' { 'registry' }
    'home/.chezmoitemplates/windows/powershell/uac-self-elevate.ps1.tmpl' { 'registry' }
    '.chezmoiroot' { $all }
    '.chezmoiversion' { $all }
    'home/.chezmoi.toml.tmpl' { $all }
    'home/.chezmoiignore.tmpl' { 'lazyvim','tacky','saves' }
    'home/.chezmoidata/deprecated.yaml' { $scoop }
    'home/.chezmoidata/windows/scoop.yaml' { $scoop; 'saves' }
    'home/.chezmoiscripts/windows/deploy/run_after_deploy-scoop.ps1.tmpl' { $scoop }
    'scripts/windows/deploy-scoop.ps1' { $scoop }
    'scripts/windows/scoop/flow.ps1' { 'flow'; continue }
    'scripts/windows/scoop/windhawk.ps1' { 'windhawk'; continue }
    'scripts/windows/scoop/merge.ps1' { 'flow','windhawk'; continue }
    'scripts/windows/scoop/*' { $scoop }
    'home/.chezmoitemplates/windows/windows-apps/flow-launcher/*' { 'flow' }
    'home/.chezmoitemplates/windows/windows-apps/windhawk/*' { 'windhawk' }
    'home/.chezmoitemplates/windows/windows-apps/InputTip-zip/*' { 'core' }
    'home/.chezmoitemplates/windows/windows-apps/chezmoi-save.lua.tmpl' { 'saves' }
    'home/dot_config/nvim/lazyvim.json*' { 'lazyvim' }
    'home/dot_config/tacky-borders/*' { 'tacky' }
    'home/dot_config/yasb/matugen/*' { 'tacky' }
    'scripts/windows/pscompletions.ps1' { 'completions' }
    'scripts/bootstrap/windows/*pscompletions*' { 'completions' }
    'home/.chezmoiscripts/windows/export/*pscompletions*' { 'completions' }
    'home/.chezmoitemplates/windows/services/rytunex.ps1' { 'registry' }
    'home/.chezmoitemplates/windows/services/maintenance.ps1' { 'registry' }
    'home/.chezmoitemplates/windows/scheduled-tasks/rytunex.ps1' { 'registry' }
    'home/.chezmoiscripts/windows/maintenance/run_onchange_after_rytunex.ps1.tmpl' { 'registry' }
    'scripts/windows/registry/restore-rytunex-maintenance.ps1' { 'registry' }
    'assets/RyTuneX/*.reg' { 'registry' }
    'doc/rytunex.md' { 'registry' }
    'manifests/windows.packages.json' { 'completions' }
}
$all | Where-Object { $_ -in $selected }

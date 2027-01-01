# Exercise the bootstrap task's real child processes with an offline module.
$moduleDir = "$Root/modules/PSCompletions"
$env:PSModulePath = "$Root/modules;$PSHOME/Modules"
$env:PSC_TEST_STORE = "$Root/aliases.json"
$task = "$Repo/scripts/bootstrap/windows/tasks/add-pscompletions.ps1"
Write-Fixture "$moduleDir/PSCompletions.psd1" "@{ModuleVersion='9.0.1'; RootModule='PSCompletions.psm1'; ScriptsToProcess=@('PSCompletions.ps1'); FunctionsToExport=@('psc')}"
Write-Fixture "$moduleDir/PSCompletions.ps1" '# Simulate the versionless startup module'
Write-Fixture "$moduleDir/PSCompletions.psm1" @'
function psc {
    $list = Get-Content $env:PSC_TEST_STORE -Raw | ConvertFrom-Json
    switch ($args[0]) {
        'list' {
            if ($args[1] -ne '--json') { throw 'Expected JSON inventory' }
            $list | ConvertTo-Json -Depth 8 -Compress
        }
        'alias' {
            if ($args.Count -ne 4 -or $args[1] -ne 'add' -or $args[2] -ne 'git') { throw 'Bad arguments' }
            if ($args[3] -eq 'silent') { return }
            $list.data.completions[0].alias += $args[3]
            $list | ConvertTo-Json -Depth 8 | Set-Content $env:PSC_TEST_STORE
        }
        default { throw 'Unexpected mutation' }
    }
}
'@
Write-Fixture $env:PSC_TEST_STORE '{"ok":true,"data":{"completions":[{"name":"git","alias":["git"]}]}}'
$path = & pwsh -NoProfile -NonInteractive -Command {
    Import-Module PSCompletions
    (Get-Command psc -Module PSCompletions -CommandType Function).Module.ModuleBase
}
Assert-That ($path -eq [IO.Path]::GetFullPath($moduleDir)) 'child uses the offline module'
. "$Repo/scripts/windows/pscompletions.ps1"
$legacy = @(ConvertFrom-LegacyPscList @('Completion Alias','---------- -----','git g'))
Assert-That ($legacy.Count -eq 1 -and $legacy[0].alias -eq 'g') 'legacy completion table'
$aliases = @('git','g','git status',"quote's")
$item = @{completion='git'; alias=$aliases}
& $task -Completions @($item)
& $task -Completions @($item)
$actual = (Get-Content $env:PSC_TEST_STORE -Raw | ConvertFrom-Json).data.completions[0].alias
Assert-That (($actual -join '|') -ceq ($aliases -join '|')) 'modern aliases survive round trip without duplication'
$failed = $false
try {
    & $task -Completions @(@{completion='git'; alias=@('git','silent')}) -WarningAction SilentlyContinue
} catch {
    $failed = $_.Exception.Message -like 'Failed to restore*git*'
}
Assert-That $failed 'detect silent alias write failure'

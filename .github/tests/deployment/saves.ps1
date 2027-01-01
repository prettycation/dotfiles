Write-Fixture "$homeDir/.chezmoidata/apps.json" '{"scoop":{"apps":[]}}'
Write-Fixture "$homeDir/.chezmoiignore" '.ignored'
$template = "$Repo/home/.chezmoitemplates/windows/windows-apps/chezmoi-save.lua.tmpl"
$hook = Invoke-Chezmoi execute-template --file $template
Write-Fixture "$Root/hook.lua" ($hook -join [Environment]::NewLine)
$env:TEST_ROOT = $Root
$env:TEST_SOURCE = $homeDir
$env:TEST_DEST = $dest
$env:NVIM_APPNAME = 'deployment-regression'
& nvim.exe --headless -u NONE -i NONE -n -l "$PSScriptRoot/saves.lua"
Assert-That ($LASTEXITCODE -eq 0) 'Neovim save status and target contents'

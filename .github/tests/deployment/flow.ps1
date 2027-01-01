# Parse the checked-in settings with the same reader used during deployment.
. "$source/scripts/windows/scoop/flow.ps1"
$directory = "$Repo/home/.chezmoitemplates/windows/windows-apps/flow-launcher/Settings"
$files = Get-ChildItem -LiteralPath $directory -File -Recurse -Include '*.json','*.json.tmpl'
foreach ($file in $files) {
    $text = (Invoke-Chezmoi execute-template --file $file.FullName) -join [Environment]::NewLine
    $null = Read-FlowSettings ([Text.Encoding]::UTF8.GetBytes($text))
}
Assert-That ($files.Name -contains 'Settings.json.tmpl') 'parse repository Flow settings'

New-Installation flow
$settings = "$persist/flow/cfg/Settings/Settings.json"
$flowRunning = $true
Test-Deploy @{App='flow'} 2 'Flow running'
Assert-That (!(Test-Path $settings)) 'running Flow blocks writes'
$flowRunning = $false
Test-Deploy @{App='flow'}
Assert-That ((Get-Content $settings -Raw | ConvertFrom-Json).Theme -eq 'one') 'initialize Flow'
Write-Fixture $settings '{"Theme":"local","CommandHistory":["local"],"GithubApiToken":"fixture-only"}'
Test-Deploy @{App='flow'}
Write-Fixture $flowFile '{"Theme":"two"}'
Test-Deploy @{App='flow'; Force=$true} 2 'review groups'
Test-Deploy @{Source=$flowFile; KeepLocal='Theme'}
Assert-That ((Get-Content $settings -Raw | ConvertFrom-Json).Theme -eq 'local') 'keep local conflict decision'
Test-Deploy @{Source=$flowFile; ApplyRepository='Theme'}
$saved = Get-Content $settings -Raw | ConvertFrom-Json
Assert-That ($saved.Theme -eq 'two' -and $saved.CommandHistory[0] -eq 'local' -and
    $saved.GithubApiToken -eq 'fixture-only' -and !(Select-String -Path $baselineFile -Pattern 'fixture-only')) 'preserve Flow history and credentials'
Write-Fixture $flowFile '{}'
Test-Deploy @{App='flow'}
Remove-Item -LiteralPath $settings
New-Installation python312
Write-Fixture "$apps/python312/current/pythonw.exe" ''
Test-Deploy @{App='flow'; Force=$true}
Assert-That (!(Test-Path $settings)) 'empty baseline protects local deletion from runtime injection'
Write-Fixture $flowFile '{"Theme":"three"}'
Test-Deploy @{Source=$flowFile; ApplyRepository='*'}
Assert-That ((Get-Content $settings -Raw | ConvertFrom-Json).Theme -eq 'three') 'explicit restoration of deleted Flow file'
Assert-That ((Get-Content $settings -Raw | ConvertFrom-Json).PluginSettings.PythonExecutablePath -like '*\python312\current\pythonw.exe') 'restore discovers temporary Python runtime'

$private = 'Settings/Plugins/Flow.Plugin.Github/Settings.json'
$mapping.scoop.apps[0].private_inputs = @{"$private.tmpl"=@('github_token')}
Save-Mapping
Write-Fixture "$homeDir/flow/$private.tmpl" '{"GithubApiToken":"{{ .github_token }}"}'
$refresh = @{Source="flow/$private.tmpl"; RefreshPrivate=$true}
Test-Deploy $refresh 2 'private inputs'
Assert-That (!(Test-Path "$persist/flow/cfg/$private")) 'missing private input never creates settings'
$dummy = [guid]::NewGuid().ToString()
Write-Fixture $config "[data]$([Environment]::NewLine)personal = true$([Environment]::NewLine)github_token = '$dummy'"
Test-Deploy @{Source="flow/$private.tmpl"; Force=$true} 2 'private inputs'
Test-Deploy $refresh
Assert-That ((Get-Content "$persist/flow/cfg/$private" -Raw | ConvertFrom-Json).GithubApiToken -eq $dummy -and
    !(Select-String -Path $cacheFile,$baselineFile -Pattern $dummy)) 'explicit private refresh keeps token out of deployment state'

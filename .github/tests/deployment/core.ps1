New-Installation plain
New-Installation tip $env:SCOOP_GLOBAL
$record = "$env:SCOOP_GLOBAL/apps/tip/current/@abgox.abyss.json"
Write-Fixture $record '{"version":2}'
Write-Fixture "$homeDir/tip.ini.tmpl" '{{ upper "hello" }}'
Write-Fixture "$homeDir/plain/raw" 'first'
Write-Fixture "$homeDir/plain/ignored" 'excluded'
Write-Fixture "$homeDir/plain/nested/msg.tmpl" '{{ template "shared" . }}'
Write-Fixture "$homeDir/.chezmoitemplates/shared" 'one'
$plain = "$persist/plain/cfg"
$tip = "$env:SCOOP_GLOBAL/persist/tip/tip.ini"
Test-Deploy @{All=$true; Preview=$true} 0 'no valid current'
Assert-That (!(Test-Path $plain) -and !(Test-Path $tip) -and !(Test-Path $cacheFile)) 'preview leaves targets and cache absent'
Test-Deploy @{App='flow'} 2 'no valid current'
Test-Deploy @{All=$true}
Assert-That ([IO.File]::ReadAllText("$plain/raw") -ceq 'first' -and !(Test-Path "$plain/ignored")) 'full deployment respects exclusions'
Assert-That ([BitConverter]::ToString([IO.File]::ReadAllBytes($tip)) -eq 'FF-FE-48-00-45-00-4C-00-4C-00-4F-00') 'global InputTip with linkless Abyss v2 and UTF-16 BOM'
Test-Deploy @{App='plain'} 0 'cache hit'
$null = New-Item -ItemType HardLink -Path "$Root/link" -Target "$plain/raw"
Write-Fixture "$plain/raw" 'drift'
Test-Deploy @{Source='plain/raw'}
Assert-That ([IO.File]::ReadAllText("$Root/link") -ceq 'first') 'repair drift without breaking hard links'
Write-Fixture "$homeDir/.chezmoitemplates/shared" 'two'
Test-Deploy @{Source='.chezmoitemplates/shared'}
Assert-That ([IO.File]::ReadAllText("$plain/nested/msg") -ceq 'two') 'shared template invalidates cached output'
Test-Deploy @{Source='../outside'} 1 'outside source root'
Write-Fixture $record '{"version":2,"links":{"files":[{"target":"relative/tip.ini"}]}}'
Test-Deploy @{App='InputTip'} 1 'abyss record scan failed'
Write-Fixture $record '{"version":2}'
Write-Fixture "$homeDir/plain/raw.tmpl" 'ambiguous'
Test-Deploy @{Source='plain/raw'} 1 'ambiguous output'
Remove-Item -LiteralPath "$homeDir/plain/raw.tmpl"
Write-Host '  ok  reject traversal, malformed links and ambiguous outputs'

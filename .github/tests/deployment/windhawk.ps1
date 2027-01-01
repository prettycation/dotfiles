. "$source/scripts/windows/scoop/windhawk.ps1"
$directory = "$Repo/home/.chezmoitemplates/windows/windows-apps/windhawk/Engine/Mods"
$files = Get-ChildItem -LiteralPath $directory -File -Filter '*.ini.tmpl'
foreach ($file in $files) {
    $text = (Invoke-Chezmoi execute-template --file $file.FullName) -join [Environment]::NewLine
    $null = Read-ModIni ([byte[]](255,254) + [Text.Encoding]::Unicode.GetBytes($text))
}
Assert-That ($files.Count -gt 0) 'parse repository Windhawk mods'

New-Installation wind
$ini = "$persist/wind/Mods/$mod.ini"
$header = @"
[Mod]
LibraryFileName=$($mod)_1.dll
Architecture=x86-64
SettingsChangeTime=123
[Settings]
"@
function Set-ModSource($Rows, $Remove = @()) {
    Write-Fixture $modFile ((@('[Mod]', '[Settings]') + $Rows) -join [Environment]::NewLine)
    $wind.remove_settings["$mod.ini"] = @($Remove)
    Save-Mapping
}
function Get-ModText { [IO.File]::ReadAllText($ini) }
Write-Fixture "$persist/wind/Mods/64/$($mod)_1.dll" ''
Write-Fixture $ini 'broken' ([Text.Encoding]::Unicode)
Test-Deploy @{All=$true; Preview=$true} 0 'skip \(invalid local mod'
Test-Deploy @{App='wind'} 2 'invalid local mod'
$targetKey = 'controlStyles[0].target'
$style = 'controlStyles[0].styles'
$rows = @("$targetKey=A", "$style[0]=X", 'controlStyles[1].target=B',
    'styleConstants[0]=a','styleConstants[1]=b','themeResourceVariables[0]=a','themeResourceVariables[1]=b')
Set-ModSource $rows
Write-Fixture $ini ((@($header) + $rows) -join [Environment]::NewLine) ([Text.Encoding]::Unicode)
Test-Deploy @{App='wind'}
$extra = "$style[1]=Y"
Write-Fixture $ini ((Get-ModText) + [Environment]::NewLine + $extra) ([Text.Encoding]::Unicode)
$rows[0] = "$targetKey=C"
Set-ModSource $rows
Test-Deploy @{App='wind'; Force=$true} 2 'review groups'
Assert-That ((Get-ModText).Contains("$targetKey=A")) 'local style conflicts with a changed target'
$decision = @{Source=$modFile; ApplyRepository='Settings.controlStyles[0]'}
Test-Deploy $decision
Assert-That ((Get-ModText).Contains($extra) -and (Get-ModText).Contains("$targetKey=C") -and
    !(Get-ModText).Contains('SettingsChangeTime=123')) 'explicit target update retains local style'
$stamp = (Get-Item $ini).LastWriteTimeUtc
Test-Deploy $decision
Assert-That ((Get-Item $ini).LastWriteTimeUtc -eq $stamp) 'no-op decision preserves timestamp'

# Keep the same repository values while adding an explicit removal. Rejected
# changes must leave both the active sequence and the accepted baseline intact.
foreach ($key in "$style[0]", $targetKey, 'styleConstants[0]', 'themeResourceVariables[0]') {
    $subset = @($rows | Where-Object { !$_.StartsWith("$key=") })
    # Drop a field first only when its group remains managed. Dropping an
    # entire constant would discard its baseline and test first-use conflicts.
    if ($key.StartsWith('controlStyles')) {
        Set-ModSource $subset
        Test-Deploy @{App='wind'}
    }
    $hash = (Get-FileHash $baselineFile).Hash
    Set-ModSource $subset @($key)
    $group = if ($key.StartsWith('controlStyles')) { 'Settings.controlStyles[0]' } else { "Settings.$key" }
    Test-Deploy @{App='wind'} 2 'review groups'
    Test-Deploy @{App='wind'; Force=$true} 2 'review groups'
    Test-Deploy @{Source=$modFile; ApplyRepository=$group} 2 'review groups'
    Assert-That ((Get-Item $ini).LastWriteTimeUtc -eq $stamp -and (Get-FileHash $baselineFile).Hash -eq $hash) "block gap at $key"
    Set-ModSource $rows
    Test-Deploy $decision
}
Set-ModSource $rows @("$style[1]")
Test-Deploy @{App='wind'; Preview=$true} 0 'write'
Assert-That ((Get-ModText).Contains($extra)) 'preview leaves trailing style intact'
Test-Deploy @{App='wind'}
Assert-That (!(Get-ModText).Contains($extra) -and (Get-ModText).Contains("$style[0]=X")) 'explicit trailing deletion changes repository fingerprint'

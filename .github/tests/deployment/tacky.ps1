$tacky = $targets
$palette = "$dest/.config/yasb/matugen/tacky-colors.txt"
$defaults = [IO.File]::ReadAllText($tacky)
Assert-That ($defaults.Contains('colors: ["#8752a3", "#cba6f7"]') -and $defaults.Contains('colors: ["#30304f", "#363c69"]')) 'default gradients'
$lines = @('floating=#EC80e1','active=#AbcD12','stack=#543Bc9','inactive=#071f09','monocle=#999999')
foreach ($colorChange in 'active=#AbcD12','active=#345678') {
    $lines[1] = $colorChange
    Write-Fixture $palette ($lines -join $crlf) ([Text.UTF8Encoding]::new($true))
    $live = $defaults
    foreach ($line in $lines) {
        $role, $color = $line.Split('=')
        if ($role -in 'active','inactive') {
            $live = $live -replace ("(?m)(^  " + $role + "_color:\s*\r?\n\s*colors: )\[[^\]]*\]"), ('${1}["' + $color + '", "' + $color + '"]')
        } else {
            $live = $live -replace ($role + '_color: "[^"]*"'), ($role + '_color: "' + $color + '"')
        }
        if (!$live.Contains($color)) { throw "Cannot update $role" }
    }
    Write-Fixture $tacky $live
    Assert-Clean "wallpaper change $colorChange survives apply"
}

$env:YASB_CONFIG_HOME = "$Root/custom yasb"
$custom = "$env:YASB_CONFIG_HOME/matugen/tacky-colors.txt"
$valid = $lines -join $crlf
foreach ($bad in '', ($lines[1..4] -join $crlf), ($valid + $crlf + $lines[0]),
    $valid.Replace('floating','active'), $valid.Replace('stack','unknown'),
    $valid.Replace('#345678','#12345g'), $valid.Replace('#345678','#12345678')) {
    Write-Fixture $custom $bad
    $preview = Invoke-Chezmoi cat --output "$Root/preview" $tacky
    Assert-That ([IO.File]::ReadAllText("$Root/preview") -ceq $defaults) 'invalid palette falls back as a group'
}
Write-Fixture $custom $valid.Replace('#345678','#abcdef')
Assert-That (((Invoke-Chezmoi cat $tacky) -join $crlf).Contains('#abcdef')) 'custom YASB directory'
Write-Fixture $custom $valid
Write-Fixture $tacky ($live.Replace('watch_config_changes: True','watch_config_changes: False'))
Assert-That ([bool](Invoke-Chezmoi diff --include=files $tacky)) 'static YAML edits stay managed'

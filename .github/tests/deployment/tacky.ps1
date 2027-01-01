$tacky = $targets
$defaults = [IO.File]::ReadAllText($tacky)
Assert-That ($defaults.Contains('colors: ["#8752a3", "#cba6f7"]') -and $defaults.Contains('colors: ["#30304f", "#363c69"]')) 'default gradients'
Write-Fixture $tacky ($defaults.Replace('watch_config_changes: True','watch_config_changes: False'))
Assert-That ([bool](Invoke-Chezmoi diff --include=files $tacky)) 'static YAML edits stay managed'

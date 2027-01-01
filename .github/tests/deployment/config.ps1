$targets = if ($Suite -eq 'lazyvim') { "$dest/.config/nvim/lazyvim.json" } else { "$dest/.config/tacky-borders/config.yaml" }
$crlf = [Environment]::NewLine
foreach ($file in $targets) { [void][IO.Directory]::CreateDirectory((Split-Path $file)) }

function Assert-Clean($Label) {
    $before = (Get-Item -LiteralPath $targets).LastWriteTimeUtc.Ticks
    $diff = Invoke-Chezmoi diff --include=files $targets
    Invoke-Chezmoi apply --include=files $targets
    $after = (Get-Item -LiteralPath $targets).LastWriteTimeUtc.Ticks
    Assert-That (-not $diff -and ($before -join ',') -eq ($after -join ',')) $Label
}

$null = Invoke-Chezmoi diff --include=files $targets
Invoke-Chezmoi apply --include=files $targets
Assert-Clean 'fresh apply is idempotent'
foreach ($platform in 'linux','darwin','linux-headless') {
    $data = @{ chezmoi = @{ os = $platform.Split('-')[0] }; headless = $platform.EndsWith('-headless') } | ConvertTo-Json -Compress
    $files = (Invoke-Chezmoi managed --override-data $data --include=files) -replace '\\','/'
    $selected = if ($Suite -eq 'lazyvim') { $files -contains '.config/nvim/lazyvim.json' }
                else { $files -notcontains '.config/tacky-borders/config.yaml' }
    Assert-That $selected "target selection for $platform"
}

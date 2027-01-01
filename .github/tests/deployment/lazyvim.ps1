$lazy = $targets
$initial = Get-Content -LiteralPath $lazy -Raw | ConvertFrom-Json -AsHashtable
Assert-That ($initial.news -is [Collections.IDictionary] -and $initial.news.'NEWS.md' -and
    $initial.extras.Count -and $initial.version) 'render LazyVim settings and news'
Write-Fixture $lazy '{"extras":[],"version":1}'
Assert-That ([bool](Invoke-Chezmoi diff --include=files $lazy)) 'managed LazyVim settings stay visible in diff'

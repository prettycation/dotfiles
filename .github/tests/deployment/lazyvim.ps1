$lazy = $targets
$initial = Get-Content -LiteralPath $lazy -Raw | ConvertFrom-Json -AsHashtable
Assert-That ($initial.news -is [Collections.IDictionary] -and !$initial.news.Count -and $initial.extras.Count) 'new LazyVim installation'
foreach ($progress in '12100', '13080') {
    $json = [IO.File]::ReadAllText($lazy)
    if ($progress -eq '12100') {
        $json = $json.Replace('"news": {}', ('"news": {' + $crlf + '    "NEWS.md": "12100"' + $crlf + '  }'))
    } else {
        $json = $json.Replace('"12100"', '"13080"')
    }
    Assert-That ($json.Contains($progress) -and !$json.EndsWith($crlf)) "LazyVim format $progress"
    Write-Fixture $lazy $json
    Assert-Clean "news $progress survives apply"
}

Write-Fixture $lazy '{"news":{"NEWS.md":"3","other":"4"},"extras":["local"],"version":1}'
$render = (Invoke-Chezmoi cat $lazy) -join $crlf | ConvertFrom-Json
Assert-That ($render.news.other -eq '4' -and $render.news.'NEWS.md' -eq '3' -and
    $render.version -eq $initial.version -and ($render.extras -join ',') -eq ($initial.extras -join ',')) 'only news comes from the target'
foreach ($invalid in '{"news":','null','{"news":[2]}','{"news":"bad"}') {
    Write-Fixture $lazy $invalid
    $null = & chezmoi.exe @cm apply --include=files --force $lazy 2>&1
    Assert-That ($LASTEXITCODE -ne 0 -and [IO.File]::ReadAllText($lazy) -ceq $invalid) "reject invalid JSON or shape $invalid"
}

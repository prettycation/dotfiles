$folder = "$Repo/home/.chezmoitemplates/windows/registry"
. "$folder/keyboard.ps1"
$asset = Get-Content "$Repo/assets/keyboard/SwapEscAndCaps.reg" -Raw
$expected = ($asset.Split('hex:')[-1].Trim() -replace ',', '').ToUpperInvariant()
$map = Get-EscCapsMap $null swap
Assert-That ([Convert]::ToHexString($map) -eq $expected) 'matches reference bytes'
Assert-That ([Convert]::ToHexString((Get-EscCapsMap $map swap)) -eq $expected) 'swap twice'
Assert-That ($null -eq (Get-EscCapsMap $map restore)) 'remove only swap'
$original = [Convert]::FromHexString('0000000000000000020000001D0038E000000000')
$merged = Get-EscCapsMap $original swap
Assert-That ([Convert]::ToHexString((Get-EscCapsMap $merged restore)) -eq [Convert]::ToHexString($original)) 'keep extended keys'
foreach ($offset in 0,8,12,14,16) {
    $bad = $original.Clone()
    $bad[$offset] = 1
    if ($offset -eq 14) { $bad[15] = 0 }
    $failed = $false
    try { Get-EscCapsMap $bad swap } catch { $failed = $true }
    Assert-That $failed "reject damaged or conflicting record at $offset"
}

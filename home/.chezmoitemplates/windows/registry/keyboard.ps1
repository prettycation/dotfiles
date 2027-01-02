function Get-EscCapsMap($Data, [ValidateSet('swap','restore')]$Mode) {
    $swap = 0x0001003a, 0x003a0001
    $other = [Collections.Generic.List[uint32]]::new()
    $seen = @{}
    $matchesFound = 0
    if ($null -ne $Data) {
        $length = $Data.Length
        if ($length -lt 16 -or ($length % 4) -or
            [BitConverter]::ToUInt64($Data,0) -ne 0 -or
            [BitConverter]::ToUInt32($Data,8) -ne ($length - 12) / 4 -or
            [BitConverter]::ToUInt32($Data,$length - 4) -ne 0) {
            throw 'Invalid Scancode Map header, count or terminator'
        }
        for ($i = 12; $i -lt $length - 4; $i += 4) {
            $sourceCode = [BitConverter]::ToUInt16($Data,$i + 2)
            $targetCode = [BitConverter]::ToUInt16($Data,$i)
            $pair = [BitConverter]::ToUInt32($Data,$i)
            if (!$sourceCode -or $seen.ContainsKey($sourceCode)) { throw 'Invalid Scancode Map source' }
            $seen[$sourceCode] = $true
            if ($pair -in $swap) { $matchesFound++ }
            elseif ($sourceCode -in 1,58 -or $targetCode -in 1,58) { throw 'Conflicting Esc/Caps mapping' }
            else { $other.Add($pair) }
        }
    }
    if ($matchesFound -eq 1) { throw 'Partial Esc/Caps swap' }
    if (($Mode -eq 'swap') -eq ($matchesFound -eq 2)) { return ,$Data }
    if ($Mode -eq 'swap') { foreach ($pair in $swap) { $other.Add($pair) } }
    if (!$other.Count) { return }
    $result = [byte[]]::new(16 + 4 * $other.Count)
    [BitConverter]::GetBytes([int]($other.Count + 1)).CopyTo($result,8)
    [Buffer]::BlockCopy($other.ToArray(),0,$result,12,4 * $other.Count)
    return ,$result
}

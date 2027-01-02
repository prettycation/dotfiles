function Invoke-RegistryProvider($Method, $Parameters, [switch]$AllowMissing) {
    $result = Invoke-CimMethod -Namespace root\default -ClassName StdRegProv -MethodName $Method -Arguments $Parameters -ErrorAction Stop
    if ($AllowMissing -and $result.ReturnValue -eq 2) { return }
    if ($null -eq $result.ReturnValue -or $result.ReturnValue -ne 0) {
        throw "$Method failed for $($Parameters.sSubKeyName) (status $($result.ReturnValue))"
    }
    $result
}

function Get-RegistryData($Key, $Name, $Type) {
    $values = Invoke-RegistryProvider EnumValues $Key -AllowMissing
    if ($null -eq $values -or $Name -notin $values.sNames) { return }
    $index = 0
    while ($values.sNames[$index] -ne $Name) { $index++ }
    $types = @{ String = 1; Binary = 3; DWORD = 4 }
    if ($values.Types[$index] -ne $types[$Type]) { throw "Unexpected type for $Name" }
    $item = Invoke-RegistryProvider "Get$($Type)Value" ($Key + @{ sValueName = $Name })
    if ($Type -eq 'String') { return $item.sValue }
    return ,$item.uValue
}

function Sync-RegistryValues {
    param([ValidateSet('Machine','User')][string]$Scope, [array]$Entries, [switch]$CheckOnly)
    $seen = @{}
    $pending = foreach ($entry in $Entries) {
        $path = $entry.Path
        $name = $entry['Name']
        $type = $entry.Type
        if (!$path -or $path -match '^HK|:|^\\|\\$|\\\\' -or
            !(($type -ceq 'Key' -and $Scope -eq 'User' -and $entry.Count -eq 2) -or
              ($name -and $type -cin 'DWORD','Binary','String' -and $entry.ContainsKey('Value')))) {
            throw "Invalid registry entry $path\$name"
        }
        $seen.Add("$path\$name", $true)
        $key = @{ hDefKey = [uint32]2147483650; sSubKeyName = $path }
        if ($Scope -eq 'User') {
            $sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
            $key = @{ hDefKey = [uint32]2147483651; sSubKeyName = "$sid\$path" }
        }
        if ($type -eq 'Key') {
            if ($null -eq (Invoke-RegistryProvider EnumValues $key -AllowMissing)) { $entry + @{ Key = $key } }
            continue
        }
        $before = Get-RegistryData $key $name $type
        $target = $entry.Value
        if ($target -is [scriptblock]) { $target = & $target $before }
        if ([object]::Equals($target,$before) -or ($type -eq 'Binary' -and
            [Collections.StructuralComparisons]::StructuralEqualityComparer.Equals($target,$before))) { continue }
        @{ Key = $key; Name = $name; Type = $type; Value = $target; Before = $before }
    }
    if ($CheckOnly) { return ($null -ne $pending) }
    foreach ($change in $pending) {
        $key = $change.Key
        if ($change.Type -eq 'Key') {
            $null = Invoke-RegistryProvider CreateKey $key
            $null = Invoke-RegistryProvider EnumValues $key
            continue
        }
        $name = $change.Name
        $type = $change.Type
        $argsMap = $key + @{ sValueName = $name }
        if ($null -eq $change.Value) {
            $null = Invoke-RegistryProvider DeleteValue $argsMap
        } else {
            if ($null -eq $change.Before) { $null = Invoke-RegistryProvider CreateKey $key }
            if ($type -eq 'String') { $argsMap.sValue = $change.Value }
            else { $argsMap.uValue = $change.Value }
            $null = Invoke-RegistryProvider "Set$($type)Value" $argsMap
        }
        $actual = Get-RegistryData $key $name $type
        if (![Collections.StructuralComparisons]::StructuralEqualityComparer.Equals($actual,$change.Value)) {
            throw "Readback failed for $name"
        }
    }
}

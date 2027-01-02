$windows = '.chezmoitemplates/windows'
$hooks = '.chezmoiscripts/windows'
foreach ($part in 'registry','powershell') {
    [void][IO.Directory]::CreateDirectory("$homeDir/$windows")
    Copy-Item "$Repo/home/$windows/$part" "$homeDir/$windows" -Recurse
}
function Render-Hook($name, $os = 'windows', $personal = 'true') {
    $file = "$Repo/home/$hooks/run_onchange_after_$name.ps1.tmpl"
    $text = (Get-Content $file -Raw).Replace('.chezmoi.os', """$os""").Replace('.personal', $personal).Replace('.ephemeral','false')
    $result = $text | & chezmoi.exe @cm execute-template
    if ($LASTEXITCODE) { throw "Failed to render $name" }
    $result | Out-String
}
$data = "$homeDir/.chezmoidata/windows"
[void][IO.Directory]::CreateDirectory($data)
Copy-Item "$Repo/home/.chezmoidata/windows/keyboard.yaml" $data
$machine = Render-Hook registry-machine
Assert-That (!$machine.Contains('Scancode Map')) 'keyboard unmanaged by default'
Set-Content "$data/keyboard.yaml" 'escCapsMode: swap'
Assert-That ((Render-Hook registry-machine).Contains("Get-EscCapsMap $([char]36)old 'swap'")) 'personal keyboard opt-in'
Assert-That (!(Render-Hook registry-machine windows false).Contains('Scancode Map')) 'exclude other machines'
Assert-That ($machine.Contains('EnableDynamicContentInWSB') -and $machine.Contains('Invoke-SelfElevatedIfNeeded')) 'machine policy and elevation'
Assert-That (!(Render-Hook registry-machine linux).Trim()) 'exclude Linux'
$null = [scriptblock]::Create($machine)
$lib = "$homeDir/$windows/registry/values.ps1"
Add-Content $lib '# registry fixture'
Assert-That ((Render-Hook registry-machine).Contains('# registry fixture')) 'helper changes invalidate hook'
. $lib

# Simulate the provider in memory. Never execute the elevation wrapper or user32.
$state = @{ Writes = 0; Kind = 4; Data = $null; Drop = $false }
function Invoke-CimMethod($MethodName, $Arguments) {
    $state.Hive = $Arguments.hDefKey
    switch ($MethodName) {
        EnumValues {
            if ($null -eq $state.Data) { return @{ReturnValue=2} }
            return @{ReturnValue=0; sNames=@('Test'); Types=@($state.Kind)}
        }
        CreateKey {}
        SetStringValue { $state.Writes++; $state.Data = $Arguments.sValue }
        GetStringValue { return @{ReturnValue=0; sValue=$state.Data} }
        SetDWORDValue {
            $state.Writes++
            if (!$state.Drop) { $state.Data = $Arguments.uValue }
        }
        GetDWORDValue { return @{ReturnValue=0; uValue=$state.Data} }
        DeleteValue { $state.Data = $null; $state.Writes++ }
        default { throw "Unexpected method $MethodName" }
    }
    @{ReturnValue=0}
}
function Expect-Failure($action, $match) {
    try { & $action } catch { if ($_.Exception.Message -match $match) { return }; throw }
    throw "Expected $match"
}
$e = @{ Path='Software\Example'; Name='Test'; Type='DWORD'; Value=[uint32]0 }
Expect-Failure { Sync-RegistryValues Machine @($e,$e) } 'already|same key'
Assert-That ((Sync-RegistryValues Machine $e -CheckOnly) -and !$state.Writes) 'preflight never writes'
Sync-RegistryValues Machine $e
Sync-RegistryValues Machine $e
Assert-That ($state.Writes -eq 1 -and $state.Hive -eq 2147483650) 'machine is idempotent'
$state.Kind = 1
Expect-Failure { Sync-RegistryValues Machine $e } 'Unexpected type'
$state.Kind = 4
$e.Value = $null
Sync-RegistryValues User $e
Sync-RegistryValues User $e
Assert-That ($state.Writes -eq 2 -and $state.Hive -eq 2147483651) 'delete once through user SID'
$state.Drop = $true
$e.Value = [uint32]1
Expect-Failure { Sync-RegistryValues Machine $e } 'Readback failed'

$state.Kind = 1
$e.Type = 'String'
$e.Value = ''
Sync-RegistryValues User $e
Sync-RegistryValues User $e
Assert-That ($state.Data -ceq '' -and $state.Writes -eq 4) 'empty string differs from deletion'

$animation = Render-Hook enable-client-animations
Assert-That (!(Render-Hook enable-client-animations windows false).Trim()) 'exclude nonpersonal animations'
$state.Data = [byte[]](158,30,7,128,16,8,6,4)
function Invoke-CimMethod($MethodName, $Arguments) {
    if ($MethodName -eq 'SetBinaryValue') { $state.Data = $Arguments.uValue }
    @{ ReturnValue=0; uValue=$state.Data.Clone() }
}
& ([scriptblock]::Create($animation.Substring($animation.IndexOf('$sid ='))))
Assert-That (($state.Data -join ',') -eq '158,30,7,128,18,8,6,4') 'animation preserves unrelated bits'

$windows = '.chezmoitemplates/windows'
$hooks = '.chezmoiscripts/windows/registry'
foreach ($part in 'registry','powershell','services','scheduled-tasks') {
    [void][IO.Directory]::CreateDirectory("$homeDir/$windows")
    Copy-Item "$Repo/home/$windows/$part" "$homeDir/$windows" -Recurse
}
$backup = "$source/assets/RyTuneX/RyTuneX_Backup.reg"
$original = Get-Content "$Repo/assets/RyTuneX/RyTuneX_Backup.reg" -Raw
function Write-Profile($text) { Write-Fixture $backup ("Windows Registry Editor Version 5.00`n`n" + $text) ([Text.Encoding]::Unicode) }
Write-Fixture $backup $original ([Text.Encoding]::Unicode)
function Render-Hook($name, $os = 'windows', $personal = 'true', $ephemeral = 'false', $headless = 'false') {
    if ($name -eq 'rytunex') { $hooks = '.chezmoiscripts/windows/maintenance' }
    $file = "$Repo/home/$hooks/run_onchange_after_$name.ps1.tmpl"
    $text = (Get-Content $file -Raw).Replace('.chezmoi.os', """$os""").Replace('.personal', $personal).Replace('.ephemeral', $ephemeral).Replace('.headless', $headless)
    $result = $text | & chezmoi.exe @cm execute-template
    if ($LASTEXITCODE) { throw "Failed to render $name" }
    $result | Out-String
}
$machine = Render-Hook registry-machine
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
$emptyKey = @{ Path='Software\Example'; Type='Key' }
Expect-Failure { Sync-RegistryValues Machine $emptyKey } 'Invalid registry entry'
Expect-Failure { Sync-RegistryValues User $emptyKey } 'EnumValues failed'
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

$header = '[HKEY_LOCAL_MACHINE\SOFTWARE\RyTuneX\Optimizations]'
$desktop = 'WindowShake','EndTask','NewsAndInterests','MyPeople','Chat'
Write-Profile ($header + "`n" + (($desktop | ForEach-Object { '"' + $_ + '"=dword:00000001' }) -join "`n"))
$userHook = Render-Hook registry-user
Assert-That ($userHook.Contains('# registry fixture')) 'user hook tracks helper changes'
Assert-That (!(Render-Hook registry-user linux).Trim()) 'exclude non-Windows'
Assert-That (!(Render-Hook registry-user windows false).Trim()) 'exclude nonpersonal desktops'
Assert-That (!(Render-Hook registry-user -headless true).Trim()) 'exclude headless'
Assert-That (!(Render-Hook registry-user -ephemeral true).Trim()) 'exclude ephemeral'
$expected = @(
    'Explorer\Advanced:DisallowShaking=1'
    'Explorer\Advanced\TaskbarDeveloperSettings:TaskbarEndTask=1'
    'Feeds:ShellFeedsTaskbarViewMode=2'
    'Explorer\Advanced\People:PeopleBand=0'
    'Explorer\Advanced:TaskbarMn=0'
)
$prefix = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value + '\Software\Microsoft\Windows\CurrentVersion\'
$writes = @{}
function Invoke-CimMethod($MethodName, $Arguments) {
    $path = $Arguments.sSubKeyName
    if ($Arguments.hDefKey -ne 2147483651 -or !$path.StartsWith($prefix)) { throw 'Unexpected registry scope' }
    if ($MethodName -eq 'EnumValues') {
        $names = @($writes.Keys | Where-Object { $writes[$_].StartsWith($path.Substring($prefix.Length) + ':') })
        return @{ReturnValue=0; sNames=$names; Types=@(4) * $names.Count}
    }
    $name = $Arguments.sValueName
    switch ($MethodName) {
        CreateKey {}
        SetDWORDValue { $writes.Add($name, ($path.Substring($prefix.Length) + ':' + $name + '=' + $Arguments.uValue)) }
        GetDWORDValue { return @{ReturnValue=0; uValue=[uint32]($writes[$name].Split('=')[-1])} }
        default { throw "Unexpected user method $MethodName" }
    }
    @{ReturnValue=0}
}
$applyUser = [scriptblock]::Create($userHook)
& $applyUser
& $applyUser
Assert-That (!(Compare-Object $expected @($writes.Values))) 'exact desktop allowlist and no repeat writes'

$profile = Get-Content "$Repo/assets/RyTuneX/RyTuneX_Backup.reg"
$rows = Get-Content "$Repo/doc/rytunex.md"
$settings = @($profile -match '^"' | ForEach-Object { $_ -replace '^"(\w+)"=(?:dword:0*([01])|"(\w+)")$', '$1=$2$3' })
$review = @($rows -match '^\| \w+ \| (0|1|Disabled) \|' | ForEach-Object { $_ -replace '^\| (\w+) \| (\w+) \|.*$', '$1=$2' })
Assert-That ($settings.Count -eq 71 -and !(Compare-Object $settings $review -CaseSensitive)) 'review each saved option and value'

# Restore fixture defaults before exercising all registry groups together.
$keyboard = "$homeDir/.chezmoidata/windows/keyboard.yaml"
if (Test-Path $keyboard) { Copy-Item "$Repo/home/.chezmoidata/windows/keyboard.yaml" $keyboard -Force }
$catalog = "$homeDir/$windows/registry/rytunex.yaml"
$yaml = Get-Content $catalog -Raw
$groups = @($yaml -split '\r?\n' -match '^\w+:$' -replace ':$','')
Assert-That ($groups.Count -eq 61 -and !($groups | Where-Object { "$_=1" -notin $settings -and "$_=0" -notin $settings })) 'reviewed groups in current profile'
Write-Profile @"
$header
"GameBar"=dword:00000001
"Cortana"=dword:00000001
"Cortana"=dword:00000000
"WindowShake"=dword:00000000
"SmartScreen"=dword:00000001
"Chat"="1"
[HKEY_LOCAL_MACHINE\SOFTWARE\Other]
"Cortana"=dword:00000001
"WindowShake"=dword:00000001
"@
$single = Render-Hook registry-machine
$oneUser = Render-Hook registry-user
Assert-That ($single.Contains('AllowGameDVR') -and !$single.Contains('AllowCortana') -and !$single.Contains('SmartScreen')) 'only reviewed DWORD switches in Optimizations'
Assert-That ($oneUser.Contains('ShowStartupPanel') -and $oneUser -notmatch 'DisallowShaking|TaskbarMn|TaskbarEndTask') 'zero, wrong type and missing switches skip desktop writes'
Assert-That (($single + $oneUser) -notmatch 'AutoSuggest|EnableStickers|AllowAdvertising|DisableAgentConnectors|ShowRewriteButton|DisableDefaultBrowserAgent') 'no deletions or policies for absent groups'
Write-Profile @"
$header
"WindowsAI"=dword:00000001
"FirefoxTelemetry"=dword:00000000
"@
$ai = (Render-Hook registry-user) + (Render-Hook registry-machine)
foreach ($name in 'UseGamingCopilot','ShowRewriteButton','DisableAIFeatures','AllowCocreator','DisableImageCreator','AllowWindowsIntelligence','ComposeEnabled','GenAILocalFoundationalModelSettings','DisableAgentConnectors','EnablePeopleProcessing','DisableSearchBoxSuggestions','EnableDynamicContentInSearchBox') {
    Assert-That ($ai.Contains($name)) "WindowsAI selects $name"
}
Assert-That ($ai -notmatch 'AppCaptureEnabled|HubsSidebarEnabled|AgentAllowed|IsEyeContactEnabled|DisableDefaultBrowserAgent') 'AI switch leaves unrelated preferences alone'
Write-Profile @"
$header
"TaskTimeouts"=dword:00000001
"TaskbarToLeft"=dword:00000001
"SystemProfile"=dword:00000001
"AutoComplete"=dword:00000000
"Stickers"=dword:00000000
"ClassicContextMenu"=dword:00000000
"SMBv1"=dword:00000000
"SMBv2"=dword:00000001
"@
$optional = Render-Hook registry-user
$performance = Render-Hook registry-machine
Assert-That (($optional + $performance) -notmatch 'InprocServer32|LanmanServer') 'disabled menu and SMB1 ignore independent SMB2 switch'
Assert-That ($optional.Contains('TaskbarAl') -and $optional.Contains('AutoEndTasks') -and !$optional.Contains('AutoSuggest')) 'explicit optional desktop groups'
Assert-That ($performance.Contains('[uint32]4294967295') -and !$performance.Contains('EnableStickers')) 'unsigned network setting and disabled deletion'
foreach ($pair in @(
    @('ClipboardSync','CloudClipboard','registry-machine','AllowCrossDeviceClipboard'),
    @('QuickAccessHistory','NewsAndInterests','registry-user','ShellFeedsTaskbarViewMode'),
    @('Drivers','TelemetryServices','registry-machine','PreventDeviceMetadataFromNetwork')
)) {
    $left, $right, $hook, $target = $pair
    foreach ($mask in 0..3) {
        Write-Profile @"
$header
"$left"=dword:0000000$($mask -band 1)
"$right"=dword:0000000$($mask -shr 1)
"@
        $rendered = Render-Hook $hook
        Assert-That ([regex]::Matches($rendered, "Name = '$target'").Count -eq [int]($mask -ne 0)) "$target selection $mask"
        if ($left -eq 'Drivers') {
            Assert-That ($rendered.Contains("Name = 'AllowTelemetry'") -eq ($mask -ge 2)) 'drivers alone do not select diagnostic policy'
            Assert-That ($rendered -notmatch 'DriverSearching') 'leave driver search intact'
        }
    }
}
Write-Profile $header
Assert-That (!(Render-Hook registry-machine).Contains('AllowGameDVR') -and !(Render-Hook registry-user).Contains('ShowStartupPanel')) 'backup alone changes both rendered hooks'
Write-Fixture $backup $original ([Text.Encoding]::Unicode)
$baselineMachine = Render-Hook registry-machine windows false
foreach ($mode in @(@('false','false','false'),@('true','true','false'),@('true','false','true'))) {
    $restricted = Render-Hook registry-machine windows $mode[0] $mode[1] $mode[2]
    Assert-That ($restricted.Trim() -ceq $baselineMachine.Trim()) 'exclude RyTuneX policies outside personal persistent desktops'
}
$allUser = Render-Hook registry-user
$allMachine = Render-Hook registry-machine
$null = [scriptblock]::Create($allMachine)
Assert-That (($allUser + $allMachine) -notmatch 'SmartScreen|FileHistory|ChromeCleanupEnabled|\.DEFAULT|AutoDownload') 'exclude sensitive targets'

Assert-That (($allUser + $allMachine) -notmatch 'TaskbarAl|AutoEndTasks|HwSchMode|SvcHostSplitDisable') 'saved zeros stay unmanaged'
$complete = 'User\Software\Microsoft\Windows\CurrentVersion\Explorer\AutoComplete'
$stickers = 'Machine\SOFTWARE\Microsoft\PolicyManager\current\device\Stickers'
$menu = 'User\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32'
$server = 'Machine\SYSTEM\CurrentControlSet\Services\LanmanServer\Parameters'
$store = @{}
$access = 'User\Control Panel\Accessibility\'
$store[$access+'StickyKeys'] = @{ Flags='1023' }
$store[$access+'Keyboard Response'] = @{ Flags='126' }
$store[$access+'ToggleKeys'] = @{ Flags='62' }
$store[$server] = @{ SMB2 = [uint32]1 }
$store[$complete] = @{ 'Append Completion' = 'yes'; AutoSuggest = 'yes'; Other = 'keep' }
$store[$stickers] = @{ EnableStickers = [uint32]1 }
function Invoke-CimMethod($MethodName, $Arguments) {
    $path = $Arguments.sSubKeyName
    if ($Arguments.hDefKey -eq 2147483651) {
        $sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
        if (!$path.StartsWith("$sid\")) { throw 'Missing user SID' }
        $path = 'User\' + $path.Substring($sid.Length + 1)
    } elseif ($Arguments.hDefKey -eq 2147483650) { $path = "Machine\$path" }
    else { throw 'Unexpected hive' }
    if ($path -match '\\Services\\' -and ($path -ne $server -or
        ($MethodName -notin 'EnumValues','CreateKey' -and $Arguments.sValueName -ne 'SMB1'))) { throw 'Unexpected service target' }
    if ($path -eq $menu) {
        if ($MethodName -eq 'CreateKey') { $store.Add($path,@{}); return @{ReturnValue=0} }
        if ($MethodName -ne 'EnumValues') { throw 'Unexpected menu value operation' }
        if (!$store.ContainsKey($path)) { return @{ReturnValue=2} }
    }
    if (!$store.ContainsKey($path)) { $store[$path] = @{} }
    $key = $store[$path]
    if ($MethodName -eq 'EnumValues') {
        $names = @($key.Keys)
        $types = @(foreach ($n in $names) { if ($key[$n] -is [string]) { 1 } else { 4 } })
        return @{ReturnValue=0; sNames=$names; Types=$types}
    }
    $n = $Arguments.sValueName
    switch ($MethodName) {
        CreateKey {}
        DeleteValue {
            if (!$key.ContainsKey($n)) { throw "Repeated deletion of $n" }
            $key.Remove($n)
        }
        SetDWORDValue { $key.Add($n,$Arguments.uValue) }
        SetStringValue {
            if ($n -eq 'Flags' -and $key[$n] -cne $Arguments.sValue) { $key[$n] = $Arguments.sValue }
            else { $key.Add($n,$Arguments.sValue) }
        }
        GetDWORDValue { return @{ReturnValue=0; uValue=$key[$n]} }
        GetStringValue { return @{ReturnValue=0; sValue=$key[$n]} }
        default { throw "Unexpected method $MethodName" }
    }
    @{ReturnValue=0}
}
Assert-That ($single.Contains('TargetReleaseVersionInfo') -and $allMachine.Contains('TargetReleaseVersionInfo')) 'update policy independent of backup'
Assert-That ($baselineMachine -notmatch 'WindowsUpdate') 'no update policy outside personal persistent desktops'
& {
    $store = @{}
    function Get-CimInstance { @{ PartOfDomain = $false } }
    $version = 'Machine\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    $wu = 'Machine\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
    $au = "$wu\AU"
    $store[$version] = @{ CurrentBuildNumber='26200'; DisplayVersion='25H2'; EditionID='Professional' }
    $store[$wu] = @{ DisableWindowsUpdateAccess=1; DoNotConnectToWindowsUpdateInternetLocations=1; AllowOptionalContent=2 }
    $store[$au] = @{ NoAutoUpdate=1; AUOptions=1; NoAutoRebootWithLoggedOnUsers=1; UseWUServer=1 }
    $policy = [scriptblock]::Create((Get-Content "$homeDir/$windows/registry/windows-update.ps1" -Raw))
    Assert-That (!(& $policy)) 'skip WSUS clients'
    $store[$au].Remove('UseWUServer')
    $store[$version].DisplayVersion = ''
    Assert-That (!(& $policy)) 'never unblock without a release'
    $store[$version].DisplayVersion = '25H2'
    $targets = @(& $policy)
    Sync-RegistryValues Machine $targets
    Assert-That (!(Sync-RegistryValues Machine $targets -CheckOnly)) 'update policy converges'
    Assert-That ($store[$wu].ProductVersion -eq 'Windows 11' -and $store[$wu].TargetReleaseVersionInfo -eq '25H2' -and $store[$wu].TargetReleaseVersion -eq 1) 'pin installed release'
    Assert-That ($store[$wu].ExcludeWUDriversInQualityUpdate -eq 1 -and $store[$wu].ContainsKey('SetAllowOptionalContent') -and $store[$wu].SetAllowOptionalContent -eq 0 -and $store[$wu].Count -eq 5) 'exclude drivers and previews and clear access blocks'
    Assert-That ($store[$au].Count -eq 1 -and $store[$au].NoAutoRebootWithLoggedOnUsers -eq 1) 'restore automatic defaults without changing reboot preferences'
}
# Evaluate only the machine declarations, never the elevation wrapper.
$start = $allMachine.IndexOf('$entries = @(')
$end = $allMachine.IndexOf('if (Sync-RegistryValues Machine')
$applyMachine = [scriptblock]::Create($allMachine.Substring($start,$end-$start) + "`nSync-RegistryValues Machine `$entries")
foreach ($pass in 1,2) {
    & ([scriptblock]::Create($allUser))
    & $applyMachine
}
Assert-That (($store.Count -gt 0) -and ($store.Values | ForEach-Object { $_.Count } | Measure-Object -Sum).Sum -eq 156) '153 profile writes plus WSB and two unrelated values'
Assert-That ($store[$server].SMB1 -is [uint32] -and $store[$server].SMB1 -eq 0 -and $store[$server].SMB2 -eq 1) 'disable server SMB1 only'
Assert-That ($store.ContainsKey($menu) -and !$store[$menu].Count) 'create empty menu key once'
$store[$menu][''] = 'existing.dll'
& ([scriptblock]::Create($allUser))
Assert-That ($store[$menu][''] -eq 'existing.dll') 'preserve existing default handler'
Assert-That ($store[$complete].Count -eq 1 -and $store[$complete].Other -eq 'keep' -and !$store[$stickers].Count) 'delete only named values once'
Assert-That ($store['Machine\SOFTWARE\Microsoft\PolicyManager\current\device\Bluetooth'].AllowAdvertising -eq 0) 'Bluetooth DWORD zero is not deletion'
Assert-That ($store['User\SOFTWARE\Microsoft\Windows\CurrentVersion\SearchSettings'].SafeSearchMode -eq 0) 'search preference is user scoped'
Assert-That ($store['User\Control Panel\Desktop'].DockMoving -is [string] -and $store['User\Control Panel\Desktop'].DockMoving -ceq '0') 'preserve DockMoving REG_SZ'
$game = $store['Machine\Software\Policies\Microsoft\Windows\GameDVR'].AllowGameDVR
Assert-That ($game -is [uint32] -and $game -eq 0) 'machine Game DVR DWORD'
Assert-That ($store['User\Software\Microsoft\GameBar'].ShowStartupPanel -eq 0) 'Game Bar user setting'
Assert-That ($store['Machine\SOFTWARE\Policies\Mozilla\Firefox'].DisableDefaultBrowserAgent -eq 1) 'Firefox agent policy'
Assert-That ($store['User\Software\Microsoft\Notepad'].ShowRewriteButton -eq 0) 'Notepad preference'
Assert-That ($store['Machine\SOFTWARE\Policies\Microsoft\Windows\WindowsAI'].DisableAgentConnectors -eq 1) 'agent connector policy'
Assert-That ($store['Machine\SOFTWARE\Policies\Microsoft\Windows\DataCollection'].AllowTelemetry -eq 0) 'diagnostic data policy'
Assert-That ($store['Machine\SOFTWARE\Microsoft\Windows\CurrentVersion\Device Metadata'].PreventDeviceMetadataFromNetwork -eq 1) 'device metadata policy'
Assert-That ($store['Machine\SOFTWARE\Policies\Microsoft\Windows\Windows Search'].EnableDynamicContentInSearchBox -eq 0) 'search highlights policy'
$view = if ([Environment]::Is64BitOperatingSystem) { '' } else { 'Wow6432Node\' }
Assert-That (@($store.Keys -like '*\VSCommon\*\SQM').Count -eq 3) 'only one VS registry branch'
foreach ($version in 14..16) {
    Assert-That ($store["Machine\SOFTWARE\$($view)Microsoft\VSCommon\$version.0\SQM"].OptIn -eq 0) "VS $version SQM"
}
Assert-That ($store[$access+'StickyKeys'].Flags -ceq '1019' -and $store[$access+'Keyboard Response'].Flags -ceq '122' -and $store[$access+'ToggleKeys'].Flags -ceq '58') 'clear only hotkey flags'
$store[$access+'StickyKeys'].Remove('Flags')
& ([scriptblock]::Create($allUser))
Assert-That (!$store[$access+'StickyKeys'].ContainsKey('Flags')) 'missing flags remain absent'
$store[$access+'StickyKeys'].Flags = 'bad'
Expect-Failure { & ([scriptblock]::Create($allUser)) } 'Invalid accessibility flags'
Assert-That ($store['Machine\SOFTWARE\Microsoft\Settings\FindMyDevice'].LocationSyncEnabled -eq 0 -and
    $store['Machine\SOFTWARE\Policies\Microsoft\FindMyDevice'].AllowFindMyDevice -eq 0 -and
    $store['Machine\SOFTWARE\Policies\Microsoft\VisualStudio\Setup'].ConcurrentDownloads -eq 2) 'device location and VS downloads'
Assert-That ($store['User\Software\Microsoft\OneDrive'].EnablePeopleProcessing -eq 0 -and
    $store['User\Software\Policies\Microsoft\Windows\Explorer'].DisableSearchBoxSuggestions -eq 1 -and
    $store['User\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'].ShowCopilotButton -eq 0) 'current user AI settings'

foreach ($render in @((Render-Hook rytunex linux),(Render-Hook rytunex windows false),
    (Render-Hook rytunex -headless true),(Render-Hook rytunex -ephemeral true))) {
    Assert-That (!$render.Trim()) 'maintenance profile boundary'
}
$hook = Render-Hook rytunex
$null = [scriptblock]::Create($hook)
# Load only function definitions and selected groups. Never run the elevation block.
. ([scriptblock]::Create($hook.Substring($hook.IndexOf('$serviceGroups ='),$hook.IndexOf('if (Get-MaintenancePlan $groups)')-$hook.IndexOf('$serviceGroups ='))))
Assert-That ($groups.Count -eq 8 -and @($serviceGroups.Values | ForEach-Object { $_ }).Count -eq 14 -and
    @($taskGroups.Values | ForEach-Object { $_ }).Count -eq 5) 'reviewed groups and target counts'
& {
    function Get-CimInstance($ClassName,$Filter,$ErrorAction) {
        if ($Filter -ne "Name='Fax'") { throw 'unexpected service query' }
        @{ State='Running'; StartMode='Auto'; DelayedAutoStart=$true }
    }
    $sample = Get-ManagedServiceState Fax
    Assert-That ($sample.Mode -eq 'delayed-auto' -and $sample.Running) 'detect delayed service startup'
    $fake = [pscustomobject]@{ Enabled=$true }
    function Get-ManagedTask($Path) { $fake }
    Set-ManagedTaskEnabled $taskGroups.FirefoxTelemetry[0] $false
    Assert-That (!$fake.Enabled) 'verify task enabled flag through adapter'
}
$restoreFile = "$Repo/scripts/windows/registry/restore-rytunex-maintenance.ps1"
$null = [scriptblock]::Create((Get-Content $restoreFile -Raw))
Assert-That ((Get-Content $restoreFile -Raw).Contains('$PSCmdlet.ShouldProcess(')) 'guard recovery with WhatIf'
$services = @{}
$tasks = @{}
$snapshots = @{}
$changes = [Collections.Generic.List[string]]::new()
function Get-OriginalState($Id) { $snapshots[$Id] }
function Save-OriginalState($Id,$State) { if (!$snapshots.ContainsKey($Id)) { $snapshots[$Id] = $State } }
function Get-ManagedServiceState($Name) { $services[$Name] }
function Get-ManagedTask($Path) { if ($deny) { throw 'access denied' }; $tasks[$Path] }
function Set-ManagedServiceState($State) { $changes.Add($State.Name); $services[$State.Name] = $State }
function Set-ManagedTaskEnabled($Path,$Enabled) { $changes.Add($Path); $tasks[$Path].Enabled = $Enabled }
$deny = $false
Assert-That (!(Get-MaintenancePlan $groups)) 'absent targets need no elevation'
& {
    $services = @{}
    foreach ($name in 'VSStandardCollectorService150','WerSvc','wercplsupport','DiagTrack','diagnosticshub.standardcollector.service','SysMain','Spooler','SensrSvc','SensorService') {
        $services[$name] = @{ Name=$name; Mode='demand'; Running=$true }
    }
    $plan = @(Get-MaintenancePlan $groups)
    Assert-That ($plan.Count -eq 5 -and ($plan | Where-Object { $_.After.Running }).Name -eq 'VSStandardCollectorService150') 'only change startup for active VS collector'
    $snapshots = @{ 'Service/VSStandardCollectorService150' = $services.VSStandardCollectorService150 }
    $services.VSStandardCollectorService150 = @{ Name='VSStandardCollectorService150'; Mode='disabled'; Running=$true }
    Assert-That (!(Get-MaintenancePlan VisualStudioTelemetry)) 'disabled running VS collector is converged'
    $services.VSStandardCollectorService150.Running = $false
    $restore = Get-MaintenancePlan @() -Restore
    Assert-That ($restore.After.Mode -eq 'demand' -and !$restore.After.Running) 'do not restart VS collector during recovery'
    $options = "$homeDir/$windows/registry/device-options.yaml"
    $defaults = Get-Content $options -Raw
    $machine = Render-Hook registry-machine
    Assert-That ($machine -notmatch 'PrefetchParameters|Microsoft\\Biometrics' -and !($groups -match 'SysMain|PrintService|SensorServices')) 'device changes default off'
    Write-Fixture $options ($defaults.Replace(': false',': true'))
    $machine = Render-Hook registry-machine
    $selected = ((Render-Hook rytunex) -split '\$groups = @\(')[-1]
    Assert-That ($machine -match 'Microsoft\\Biometrics' -and ($machine -split 'PrefetchParameters').Count -eq 4) 'device policies require consent'
    Assert-That ($selected.Contains("'SysMain'") -and $selected.Contains("'PrintService'") -and $selected.Contains("'SensorServices'")) 'device services require consent'
    Write-Profile $header
    Assert-That ((Render-Hook registry-machine) -notmatch 'PrefetchParameters|Microsoft\\Biometrics' -and ((Render-Hook rytunex) -split '\$groups = @\(')[-1] -notmatch 'SysMain|PrintService|SensorServices') 'device options cannot override backup'
    Write-Fixture $options $defaults
    Write-Fixture $backup $original ([Text.Encoding]::Unicode)
}
$services.Fax = @{ Name='Fax'; Mode='delayed-auto'; Running=$true }
$agent = $taskGroups.FirefoxTelemetry[0]
$tasks[$agent] = @{ Enabled=$true }
$tasks[$agent+'-other'] = @{ Enabled=$true }
$deny = $true
Expect-Failure { Invoke-MaintenancePlan @(Get-MaintenancePlan $groups) } 'access denied'
Assert-That (!$changes.Count -and !$snapshots.Count) 'complete preflight before mutation'
$deny = $false
$snapshots['Service/Fax'] = @{ Mode='disabled'; Running=$true }
Expect-Failure { Get-MaintenancePlan $groups } 'Invalid backup'
$snapshots.Clear()
Expect-Failure {
    function Save-OriginalState($Id,$State) { if ($Id -like 'Task/*') { throw 'backup failed' } }
    Invoke-MaintenancePlan @(Get-MaintenancePlan $groups)
} 'backup failed'
Assert-That (!$changes.Count) 'failed snapshot prevents all changes'
foreach ($iteration in 1,2) { Invoke-MaintenancePlan @(Get-MaintenancePlan $groups) }
Assert-That ($changes.Count -eq 2 -and $snapshots.Count -eq 2 -and !$tasks[$agent].Enabled -and
    $tasks[$agent+'-other'].Enabled -and $services.Fax.Mode -eq 'disabled' -and !$services.Fax.Running) 'disable once by exact name'
$services.Fax.Mode = 'demand'
Invoke-MaintenancePlan @(Get-MaintenancePlan $groups)
$snapshots['Service/Other'] = @{ Mode='auto'; Running=$true }
foreach ($iteration in 1,2) { Invoke-MaintenancePlan @(Get-MaintenancePlan -Restore) -Restore }
Assert-That ($changes.Count -eq 5 -and $services.Fax.Mode -eq 'delayed-auto' -and $services.Fax.Running -and $tasks[$agent].Enabled) 'restore original state once'
Write-Profile @"
$header
"FaxService"=dword:00000001
"FaxService"=dword:00000000
"Other"=dword:00000001
"FirefoxTelemetry"=dword:00000001
"@
$filtered = (Render-Hook rytunex) -split '\$groups = @\('
Assert-That ($filtered[-1].Contains("'FirefoxTelemetry'") -and $filtered[-1] -notmatch 'FaxService|NvidiaTelemetry|Other') 'only selected groups reach maintenance'
Write-Fixture $backup $original ([Text.Encoding]::Unicode)

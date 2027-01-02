# Keep update servicing independent of the imported RyTuneX profile.
function Get-DesktopUpdatePolicy {
    $version = @{ hDefKey = [uint32]2147483650; sSubKeyName = 'SOFTWARE\Microsoft\Windows NT\CurrentVersion' }
    $build = Get-RegistryData $version CurrentBuildNumber String
    $release = Get-RegistryData $version DisplayVersion String
    $edition = Get-RegistryData $version EditionID String
    if ($edition -notin 'Professional','ProfessionalN' -or $build -notmatch '^\d{5}$' -or
        [int]$build -lt 22621 -or $release -cnotmatch '^\d{2}H[12]$') {
        Write-Warning 'Skipping update policy outside a recognized Windows 11 Pro installation.'
        return
    }

    $wu = 'SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
    $key = @{ hDefKey = $version.hDefKey; sSubKeyName = $wu }
    $au = @{ hDefKey = $version.hDefKey; sSubKeyName = "$wu\AU" }
    if ((Get-RegistryData $key WUServer String) -or (Get-RegistryData $au UseWUServer DWORD) -or
        (Get-CimInstance Win32_ComputerSystem -ErrorAction Stop).PartOfDomain) {
        Write-Warning 'Skipping update policy on domain or WSUS clients.'
        return
    }
    if ([int]$release.Substring(0,2) -le 24) {
        Write-Warning "Windows 11 Pro $release is out of support. A release pin cannot extend security updates or guarantee a permanent block."
    }

    @{ Path = $wu; Name = 'ProductVersion'; Type = 'String'; Value = 'Windows 11' }
    @{ Path = $wu; Name = 'TargetReleaseVersionInfo'; Type = 'String'; Value = $release }
    @{ Path = $wu; Name = 'TargetReleaseVersion'; Type = 'DWORD'; Value = [uint32]1 }
    @{ Path = $wu; Name = 'ExcludeWUDriversInQualityUpdate'; Type = 'DWORD'; Value = [uint32]1 }
    @{ Path = $wu; Name = 'SetAllowOptionalContent'; Type = 'DWORD'; Value = [uint32]0 }
    foreach ($name in 'AllowOptionalContent','DisableWindowsUpdateAccess','DoNotConnectToWindowsUpdateInternetLocations') {
        @{ Path = $wu; Name = $name; Type = 'DWORD'; Value = $null }
    }
    foreach ($name in 'AUOptions','NoAutoUpdate') {
        @{ Path = $au.sSubKeyName; Name = $name; Type = 'DWORD'; Value = $null }
    }
}
Get-DesktopUpdatePolicy

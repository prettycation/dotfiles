param(
  [Parameter(Mandatory = $true)]
  $Context
)

$ErrorActionPreference = "Stop"

Write-Step "Installing Required Scoop Groups"

# 行为规则：
#   1. 只处理 manifests/windows.packages.json 中 selection = required 的 Scoop 组
#   2. 跳过组内标记为 optional 的包。后续交互步骤不会再处理 required 组
#   3. installMode = manual 的包不自动安装，只汇总提醒
#   4. installMode = skip 的包直接跳过
#   5. 如果当前不是 Core 版且 pwsh 命令在安装后才可用，则提示切换到 pwsh 后重跑

$windowsPackages = $Context.WindowsPackages
if ($null -eq $windowsPackages)
{
  throw "Context.WindowsPackages is null."
}

Assert-ManifestHasScoopGroups -WindowsPackages $windowsPackages

function Get-ObjectPropValue
{
  <#
    .SYNOPSIS
        安全读取对象属性，属性不存在时返回 fallback。
    #>
  param(
    [object]$Object,
    [string]$Name,
    [object]$Fallback = $null
  )

  if ($null -ne $Object -and $Object.PSObject.Properties[$Name])
  {
    return $Object.$Name
  }

  return $Fallback
}

function Get-RequiredGroupObjects
{
  <#
    .SYNOPSIS
        从 manifest.scoopGroups 中筛出 selection = required 的组。
    #>
  param(
    [Parameter(Mandatory = $true)]
    [object]$Manifest
  )

  $result = @()

  if (-not $Manifest.PSObject.Properties["scoopGroups"] -or $null -eq $Manifest.scoopGroups)
  {
    return @()
  }

  foreach ($groupProp in $Manifest.scoopGroups.PSObject.Properties)
  {
    $groupId = [string]$groupProp.Name
    $group   = $groupProp.Value

    $selection = [string](Get-ObjectPropValue -Object $group -Name "selection" -Fallback "optional")
    if ($selection -ne "required")
    {
      continue
    }

    $result += [PSCustomObject]@{
      Id              = $groupId
      Title           = [string](Get-ObjectPropValue -Object $group -Name "title" -Fallback $groupId)
      Description     = [string](Get-ObjectPropValue -Object $group -Name "description" -Fallback "")
      Selection       = $selection
      PromptOrder     = [int](Get-ObjectPropValue -Object $group -Name "promptOrder" -Fallback 999)
      InstallPriority = [int](Get-ObjectPropValue -Object $group -Name "installPriority" -Fallback 500)
      Buckets         = Get-ObjectPropValue -Object $group -Name "buckets" -Fallback $null
      PackageOptions  = Get-ObjectPropValue -Object $group -Name "packageOptions" -Fallback $null
    }
  }

  return @($result | Sort-Object InstallPriority, PromptOrder, Title)
}

function Get-RequiredGroupPackageSpecs
{
  <#
    .SYNOPSIS
        展开 required 组下的 bucket/package 列表，并合并 packageOptions。
    .DESCRIPTION
        排除 selection=optional 或 installMode=skip 的包，保留 manual 包供调用方提示。
    #>
  param(
    [Parameter(Mandatory = $true)]
    [object]$Group
  )

  $specs = @()

  if ($null -eq $Group.Buckets)
  {
    return @()
  }

  foreach ($bucketProp in $Group.Buckets.PSObject.Properties)
  {
    $bucketName = [string]$bucketProp.Name
    $packageNames = @($bucketProp.Value)
    $bucketPackageOptions = $null

    if ($null -ne $Group.PackageOptions -and $Group.PackageOptions.PSObject.Properties[$bucketName])
    {
      $bucketPackageOptions = $Group.PackageOptions.$bucketName
    }

    foreach ($pkg in $packageNames)
    {
      $packageName = [string]$pkg
      $packageOption = $null

      if ($null -ne $bucketPackageOptions -and $bucketPackageOptions.PSObject.Properties[$packageName])
      {
        $packageOption = $bucketPackageOptions.$packageName
      }

      $packageSelection = [string](Get-ObjectPropValue -Object $packageOption -Name "selection" -Fallback "required")
      if ($packageSelection -eq "optional")
      {
        continue
      }

      $installMode = [string](Get-ObjectPropValue -Object $packageOption -Name "installMode" -Fallback "auto")
      if ($installMode -eq "skip")
      {
        continue
      }

      $packagePriority = [int](Get-ObjectPropValue -Object $packageOption -Name "installPriority" -Fallback $Group.InstallPriority)
      $requiresAdmin   = [bool](Get-ObjectPropValue -Object $packageOption -Name "requiresAdmin" -Fallback $false)
      $notes           = [string](Get-ObjectPropValue -Object $packageOption -Name "notes" -Fallback "")

      $packageRef = if ($bucketName -and $bucketName -ne "main")
      { "$bucketName/$packageName" 
      } else
      { $packageName 
      }

      $specs += [PSCustomObject]@{
        GroupId              = $Group.Id
        GroupTitle           = $Group.Title
        GroupInstallPriority = [int]$Group.InstallPriority
        Bucket               = $bucketName
        Name                 = $packageName
        PackageRef           = $packageRef
        Selection            = $packageSelection
        InstallMode          = $installMode
        InstallPriority      = $packagePriority
        RequiresAdmin        = $requiresAdmin
        Notes                = $notes
      }
    }
  }

  return @($specs | Sort-Object GroupInstallPriority, InstallPriority, Bucket, Name)
}

$requiredGroups = @(Get-RequiredGroupObjects -Manifest $windowsPackages)

if ($requiredGroups.Count -eq 0)
{
  Write-Host "  No required Scoop groups found." -ForegroundColor DarkGray
  Write-OK "Required Scoop group step complete"
  return
}

Write-Host "  Required groups to install:" -ForegroundColor Gray
foreach ($group in $requiredGroups)
{
  Write-Host ("    - {0} [{1}]" -f $group.Title, $group.Id) -ForegroundColor White
  if ($group.Description)
  {
    Write-Host ("      {0}" -f $group.Description) -ForegroundColor DarkGray
  }
}

$hadPwshBefore   = Test-CommandExists "pwsh"
$runningInPwsh7  = ($PSVersionTable.PSEdition -eq "Core")

# 以 PackageRef 去重，避免多个组重复安装同一个包。
$plannedPackages = @{}
$manualPackages  = @()
$installResults  = @()

foreach ($group in $requiredGroups)
{
  Write-Host ""
  Write-Host ("  Group: {0}" -f $group.Title) -ForegroundColor Cyan

  $packageSpecs = @(Get-RequiredGroupPackageSpecs -Group $group)
  if ($packageSpecs.Count -eq 0)
  {
    Write-Host "    No auto-install packages in this required group." -ForegroundColor DarkGray
    continue
  }

  foreach ($pkg in $packageSpecs)
  {
    if ($plannedPackages.ContainsKey($pkg.PackageRef))
    {
      Write-Host ("    Skip duplicate package: {0}" -f $pkg.PackageRef) -ForegroundColor DarkGray
      continue
    }

    $plannedPackages[$pkg.PackageRef] = $true

    if ($pkg.InstallMode -eq "manual")
    {
      $manualPackages += $pkg
      Write-Warn "Manual package skipped: $($pkg.PackageRef)"
      if ($pkg.Notes)
      {
        Write-Host ("      {0}" -f $pkg.Notes) -ForegroundColor DarkGray
      }
      continue
    }

    $installResult = Install-ScoopApp -App $pkg.Name -Bucket $pkg.Bucket
    $installResults += $installResult
  }
}

# 完成必选组后重新加载 PATH，再检查 pwsh 命令是否可用。
Update-PathEnvironment

$hasPwshAfter = Test-CommandExists "pwsh"

if (-not $hadPwshBefore -and $hasPwshAfter -and -not $runningInPwsh7)
{
  Write-Host "`n============================================================" -ForegroundColor Green
  Write-Host "  ✓  PowerShell 7 installed successfully!" -ForegroundColor Green
  Write-Host "============================================================" -ForegroundColor Green
  Write-Host ""
  Write-Host "Please CLOSE this window and re-run bootstrap under PowerShell 7 (pwsh)." -ForegroundColor Cyan
  Write-Host "This ensures later steps run in the intended shell environment." -ForegroundColor Gray
  exit 0
}

if ($manualPackages.Count -gt 0)
{
  Write-Host ""
  Write-Warn "Required group packages that need manual handling:"
  foreach ($pkg in $manualPackages)
  {
    Write-Warn "  $($pkg.PackageRef) [$($pkg.GroupTitle)]"
    if ($pkg.Notes)
    {
      Write-Host ("      {0}" -f $pkg.Notes) -ForegroundColor DarkGray
    }
  }
}

Write-ScoopPackageHints -InstallResults @($installResults)

Write-OK "Required Scoop groups installed"

#Requires -RunAsAdministrator
[CmdletBinding(SupportsShouldProcess)]
param()

$ErrorActionPreference = 'Stop'
$templates = "$PSScriptRoot/../../../home/.chezmoitemplates/windows"
. "$templates/services/rytunex.ps1"
. "$templates/scheduled-tasks/rytunex.ps1"
. "$templates/services/maintenance.ps1"

$plan = @(Get-MaintenancePlan -Restore)
if ($plan.Count -and $PSCmdlet.ShouldProcess(($plan.Id -join ', '), 'Restore first RyTuneX service and task snapshots')) {
    Invoke-MaintenancePlan $plan -Restore
}

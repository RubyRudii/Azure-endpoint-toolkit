<#
.SYNOPSIS
    Azure Automation runbook: daily Intune compliance, encryption and stale-device summary.
.DESCRIPTION
    Runs on the Automation account's system-assigned managed identity (no secrets).
    Writes one JSON summary to the output stream. With the diagnostic settings from
    infra/main.bicep, job output lands in Log Analytics (AzureDiagnostics, JobStreams).

    Required Graph application permission on the managed identity:
      DeviceManagementManagedDevices.Read.All
    Grant it with infra/Grant-GraphPermission.ps1.

    This file is self-contained on purpose, so Automation can import it from a raw URL.
.PARAMETER StaleAfterDays
    Days without a check-in before a device counts as stale.
#>
param(
    [Parameter()]
    [ValidateRange(1, 3650)]
    [int]$StaleAfterDays = 90
)

$ErrorActionPreference = 'Stop'

Connect-MgGraph -Identity -NoWelcome | Out-Null

$select = 'id,deviceName,operatingSystem,complianceState,isEncrypted,lastSyncDateTime'
$uri = "https://graph.microsoft.com/v1.0/deviceManagement/managedDevices?`$select=$select"
$devices = [System.Collections.Generic.List[object]]::new()

while ($uri) {
    $page = Invoke-MgGraphRequest -Method GET -Uri $uri -OutputType PSObject
    foreach ($device in @($page.value)) {
        $devices.Add($device)
    }
    $uri = $null
    if ($page.PSObject.Properties.Name -contains '@odata.nextLink') {
        $uri = $page.'@odata.nextLink'
    }
}

$now = [datetime]::UtcNow
$staleNames = [System.Collections.Generic.List[string]]::new()
$neverSynced = 0

foreach ($device in $devices) {
    $raw = $device.lastSyncDateTime
    $lastSync = $null
    if ($raw -is [datetime]) {
        $lastSync = $raw.ToUniversalTime()
    }
    elseif ($raw) {
        $lastSync = [datetimeoffset]::Parse([string]$raw, [cultureinfo]::InvariantCulture).UtcDateTime
    }

    if ($null -eq $lastSync -or $lastSync.Year -le 1) {
        $neverSynced++
    }
    elseif (($now - $lastSync).TotalDays -ge $StaleAfterDays) {
        $staleNames.Add($device.deviceName)
    }
}

$byState = @{}
foreach ($group in ($devices | Group-Object -Property complianceState)) {
    $byState[[string]$group.Name] = $group.Count
}

$summary = [ordered]@{
    reportType          = 'EndpointToolkit.DailySummary'
    generatedUtc        = $now.ToString('yyyy-MM-ddTHH:mm:ssZ')
    totalDevices        = $devices.Count
    complianceByState   = $byState
    nonCompliant        = @($devices | Where-Object { $_.complianceState -ne 'compliant' }).Count
    unencrypted         = @($devices | Where-Object { -not $_.isEncrypted }).Count
    staleAfterDays      = $StaleAfterDays
    staleDevices        = $staleNames.Count
    neverSynced         = $neverSynced
    staleDeviceNames    = @($staleNames | Select-Object -First 50)
}

Write-Output ($summary | ConvertTo-Json -Depth 4 -Compress)

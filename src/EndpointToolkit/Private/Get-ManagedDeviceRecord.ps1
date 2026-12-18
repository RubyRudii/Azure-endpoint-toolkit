function Get-ManagedDeviceRecord {
    <#
    .SYNOPSIS
        Pulls every Intune managed device from Graph and returns flat, report-friendly records.
    #>
    [CmdletBinding()]
    [OutputType([psobject])]
    param(
        [Parameter()]
        [string[]]$OperatingSystem,

        [Parameter()]
        [datetime]$AsOf = [datetime]::UtcNow
    )

    $uri = '{0}/deviceManagement/managedDevices?$select={1}' -f $script:GraphBaseUri, $script:ManagedDeviceSelect

    foreach ($device in Invoke-GraphPagedRequest -Uri $uri) {
        if ($OperatingSystem -and $device.operatingSystem -notin $OperatingSystem) {
            continue
        }

        $lastSync = ConvertTo-UtcDateTime -Value $device.lastSyncDateTime
        $daysSinceSync = $null
        if ($null -ne $lastSync) {
            $daysSinceSync = [int][math]::Floor(($AsOf.ToUniversalTime() - $lastSync).TotalDays)
        }

        [pscustomobject]@{
            PSTypeName        = 'EndpointToolkit.DeviceRecord'
            DeviceName        = $device.deviceName
            UserPrincipalName = $device.userPrincipalName
            OperatingSystem   = $device.operatingSystem
            OSVersion         = $device.osVersion
            ComplianceState   = $device.complianceState
            IsEncrypted       = [bool]$device.isEncrypted
            OwnerType         = $device.managedDeviceOwnerType
            Model             = $device.model
            SerialNumber      = $device.serialNumber
            LastSyncDateTime  = $lastSync
            DaysSinceSync     = $daysSinceSync
            Id                = $device.id
        }
    }
}

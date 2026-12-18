function Find-StaleDevice {
    <#
    .SYNOPSIS
        Finds Intune devices that have not checked in for a given number of days.
    .DESCRIPTION
        Read-only. Nothing is changed in the tenant. Devices that have never synced are
        included unless -ExcludeNeverSynced is set. To act on the results, pipe them to
        Invoke-DeviceRetire, which supports -WhatIf and asks for confirmation.
    .PARAMETER DaysInactive
        Minimum number of days since the last check-in. Defaults to 90.
    .EXAMPLE
        Find-StaleDevice -DaysInactive 60 | Export-ToolkitReport -Path .\stale.csv
    .EXAMPLE
        Find-StaleDevice -DaysInactive 180 | Invoke-DeviceRetire -WhatIf
    #>
    [CmdletBinding()]
    [OutputType('EndpointToolkit.DeviceRecord')]
    param(
        [Parameter()]
        [ValidateRange(1, 3650)]
        [int]$DaysInactive = 90,

        [Parameter()]
        [string[]]$OperatingSystem,

        [Parameter()]
        [switch]$ExcludeNeverSynced
    )

    Get-ManagedDeviceRecord -OperatingSystem $OperatingSystem |
        Where-Object {
            if ($null -eq $_.DaysSinceSync) {
                -not $ExcludeNeverSynced
            }
            else {
                $_.DaysSinceSync -ge $DaysInactive
            }
        } |
        Sort-Object -Property @{ Expression = { if ($null -eq $_.DaysSinceSync) { [int]::MaxValue } else { $_.DaysSinceSync } }; Descending = $true }, DeviceName
}

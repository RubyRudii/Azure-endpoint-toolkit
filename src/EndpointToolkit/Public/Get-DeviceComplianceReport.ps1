function Get-DeviceComplianceReport {
    <#
    .SYNOPSIS
        Lists Intune managed devices with their compliance state.
    .DESCRIPTION
        Returns one record per device. Pipe the output to Export-ToolkitReport to save it
        as CSV, JSON or a self-contained HTML report.
    .PARAMETER OperatingSystem
        Only include these platforms, for example Windows, iOS, Android, macOS.
    .PARAMETER NonCompliantOnly
        Only return devices whose compliance state is not 'compliant'.
    .EXAMPLE
        Get-DeviceComplianceReport -NonCompliantOnly | Export-ToolkitReport -Path .\noncompliant.html
    .EXAMPLE
        Get-DeviceComplianceReport -OperatingSystem Windows | Group-Object ComplianceState
    #>
    [CmdletBinding()]
    [OutputType('EndpointToolkit.DeviceRecord')]
    param(
        [Parameter()]
        [string[]]$OperatingSystem,

        [Parameter()]
        [switch]$NonCompliantOnly
    )

    $records = Get-ManagedDeviceRecord -OperatingSystem $OperatingSystem

    if ($NonCompliantOnly) {
        $records = $records | Where-Object { $_.ComplianceState -ne 'compliant' }
    }

    $records | Sort-Object -Property ComplianceState, DeviceName
}

function Get-EncryptionAudit {
    <#
    .SYNOPSIS
        Reports disk encryption status (BitLocker, FileVault, device encryption) across managed devices.
    .DESCRIPTION
        Uses the isEncrypted value Intune reports for each device. Use -UnencryptedOnly to get
        a remediation list.
    .EXAMPLE
        Get-EncryptionAudit -UnencryptedOnly | Export-ToolkitReport -Path .\unencrypted.html -SummaryProperty OperatingSystem
    .EXAMPLE
        Get-EncryptionAudit | Group-Object OperatingSystem, IsEncrypted -NoElement
    #>
    [CmdletBinding()]
    [OutputType('EndpointToolkit.DeviceRecord')]
    param(
        [Parameter()]
        [string[]]$OperatingSystem,

        [Parameter()]
        [switch]$UnencryptedOnly
    )

    $records = Get-ManagedDeviceRecord -OperatingSystem $OperatingSystem

    if ($UnencryptedOnly) {
        $records = $records | Where-Object { -not $_.IsEncrypted }
    }

    $records | Sort-Object -Property IsEncrypted, OperatingSystem, DeviceName
}

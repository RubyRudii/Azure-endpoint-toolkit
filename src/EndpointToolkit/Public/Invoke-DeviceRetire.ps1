function Invoke-DeviceRetire {
    <#
    .SYNOPSIS
        Retires Intune managed devices (removes company data and management). Destructive.
    .DESCRIPTION
        Sends the Graph 'retire' action for each device piped in. This removes company data,
        apps and profiles from the device and stops managing it. It does NOT factory-reset the device.

        Safety rails:
          * ConfirmImpact is High, so PowerShell asks before every device unless you pass -Confirm:$false.
          * -WhatIf shows what would happen without calling Graph.
          * Requires a connection with -IncludeWriteScopes (DeviceManagementManagedDevices.PrivilegedOperations.All).
    .EXAMPLE
        Find-StaleDevice -DaysInactive 180 | Invoke-DeviceRetire -WhatIf
    .EXAMPLE
        Find-StaleDevice -DaysInactive 180 -OperatingSystem Windows | Invoke-DeviceRetire
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    [OutputType([psobject])]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidatePattern('^[0-9a-fA-F-]{36}$')]
        [string]$Id,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string]$DeviceName = '(unknown)'
    )

    process {
        $target = '{0} ({1})' -f $DeviceName, $Id

        if (-not $PSCmdlet.ShouldProcess($target, 'Retire Intune managed device')) {
            return
        }

        $uri = '{0}/deviceManagement/managedDevices/{1}/retire' -f $script:GraphBaseUri, $Id

        try {
            Invoke-MgGraphRequest -Method POST -Uri $uri -ErrorAction Stop | Out-Null
            [pscustomobject]@{ DeviceName = $DeviceName; Id = $Id; Action = 'Retire'; Status = 'Requested'; Error = $null }
        }
        catch {
            Write-Error -Message "Retire failed for $target : $($_.Exception.Message)" -ErrorAction Continue
            [pscustomobject]@{ DeviceName = $DeviceName; Id = $Id; Action = 'Retire'; Status = 'Failed'; Error = $_.Exception.Message }
        }
    }
}

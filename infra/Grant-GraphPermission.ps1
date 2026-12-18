<#
.SYNOPSIS
    Grants Microsoft Graph application permissions to a managed identity.
.DESCRIPTION
    Managed identities can't be given Graph permissions in the portal, so this script assigns
    the app roles directly. It is idempotent: roles that are already assigned are skipped.

    You must sign in as someone who can grant admin consent
    (Privileged Role Administrator or Global Administrator) in your lab tenant.
.PARAMETER ManagedIdentityObjectId
    Object ID of the managed identity's service principal. infra/main.bicep outputs it as
    managedIdentityObjectId.
.PARAMETER Permission
    Graph application permissions to grant. Defaults to the read-only scope the runbook needs.
.EXAMPLE
    ./infra/Grant-GraphPermission.ps1 -ManagedIdentityObjectId 00000000-0000-0000-0000-000000000000 -WhatIf
.EXAMPLE
    ./infra/Grant-GraphPermission.ps1 -ManagedIdentityObjectId $principalId -TenantId contoso.onmicrosoft.com
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)]
    [ValidatePattern('^[0-9a-fA-F-]{36}$')]
    [string]$ManagedIdentityObjectId,

    [Parameter()]
    [ValidateNotNullOrEmpty()]
    [string[]]$Permission = @('DeviceManagementManagedDevices.Read.All'),

    [Parameter()]
    [string]$TenantId
)

$ErrorActionPreference = 'Stop'
$graphAppId = '00000003-0000-0000-c000-000000000000'
$graphBase = 'https://graph.microsoft.com/v1.0'

$connectParams = @{
    Scopes    = @('Application.Read.All', 'AppRoleAssignment.ReadWrite.All')
    NoWelcome = $true
}
if ($TenantId) {
    $connectParams.TenantId = $TenantId
}
Connect-MgGraph @connectParams | Out-Null

$graphSp = (Invoke-MgGraphRequest -Method GET -OutputType PSObject `
        -Uri "$graphBase/servicePrincipals?`$filter=appId eq '$graphAppId'&`$select=id,appRoles").value | Select-Object -First 1
if (-not $graphSp) {
    throw 'Could not find the Microsoft Graph service principal in this tenant.'
}

$existing = @((Invoke-MgGraphRequest -Method GET -OutputType PSObject `
            -Uri "$graphBase/servicePrincipals/$ManagedIdentityObjectId/appRoleAssignments").value)

foreach ($name in $Permission) {
    $role = $graphSp.appRoles | Where-Object { $_.value -eq $name -and $_.allowedMemberTypes -contains 'Application' }
    if (-not $role) {
        Write-Error "'$name' is not a Microsoft Graph application permission." -ErrorAction Continue
        continue
    }

    if ($existing | Where-Object { $_.appRoleId -eq $role.id -and $_.resourceId -eq $graphSp.id }) {
        Write-Information "Already granted: $name" -InformationAction Continue
        continue
    }

    if ($PSCmdlet.ShouldProcess($ManagedIdentityObjectId, "Grant Microsoft Graph application permission '$name'")) {
        $body = @{
            principalId = $ManagedIdentityObjectId
            resourceId  = $graphSp.id
            appRoleId   = $role.id
        } | ConvertTo-Json

        Invoke-MgGraphRequest -Method POST -Uri "$graphBase/servicePrincipals/$ManagedIdentityObjectId/appRoleAssignments" `
            -Body $body -ContentType 'application/json' | Out-Null
        Write-Information "Granted: $name" -InformationAction Continue
    }
}

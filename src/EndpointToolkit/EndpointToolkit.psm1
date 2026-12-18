#Requires -Version 7.2

$script:GraphBaseUri = 'https://graph.microsoft.com/v1.0'

# Least-privilege scopes. Reporting only needs read; retire needs the privileged-operations scope.
$script:ReadScopes = @('DeviceManagementManagedDevices.Read.All')
$script:WriteScopes = @('DeviceManagementManagedDevices.PrivilegedOperations.All')

# Properties requested from /deviceManagement/managedDevices. Keeping $select tight keeps calls fast.
$script:ManagedDeviceSelect = @(
    'id'
    'deviceName'
    'userPrincipalName'
    'operatingSystem'
    'osVersion'
    'complianceState'
    'isEncrypted'
    'managedDeviceOwnerType'
    'model'
    'serialNumber'
    'lastSyncDateTime'
) -join ','

$private = @(Get-ChildItem -Path (Join-Path $PSScriptRoot 'Private') -Filter '*.ps1' -ErrorAction SilentlyContinue)
$public = @(Get-ChildItem -Path (Join-Path $PSScriptRoot 'Public') -Filter '*.ps1' -ErrorAction SilentlyContinue)

foreach ($file in @($private + $public)) {
    . $file.FullName
}

Export-ModuleMember -Function $public.BaseName

@{
    RootModule           = 'EndpointToolkit.psm1'
    ModuleVersion        = '0.1.0'
    GUID                 = '6f0c2a8e-4d1b-4c7e-9a52-3e8b7d1f2c90'
    Author               = 'RubyRudii'
    Copyright            = '(c) 2026 RubyRudii. MIT License.'
    Description          = 'Read-first Intune / Microsoft Graph reporting toolkit: device compliance, stale devices, and encryption audits with CSV, JSON and HTML output.'
    PowerShellVersion    = '7.2'
    CompatiblePSEditions = @('Core')

    FunctionsToExport    = @(
        'Connect-EndpointToolkit'
        'Get-DeviceComplianceReport'
        'Find-StaleDevice'
        'Get-EncryptionAudit'
        'Invoke-DeviceRetire'
        'Export-ToolkitReport'
    )
    CmdletsToExport      = @()
    VariablesToExport    = @()
    AliasesToExport      = @()

    PrivateData          = @{
        PSData = @{
            Tags       = @('Intune', 'MicrosoftGraph', 'Azure', 'Endpoint', 'Compliance', 'Reporting')
            LicenseUri = 'https://github.com/RubyRudii/azure-endpoint-toolkit/blob/main/LICENSE'
            ProjectUri = 'https://github.com/RubyRudii/azure-endpoint-toolkit'
        }
    }
}

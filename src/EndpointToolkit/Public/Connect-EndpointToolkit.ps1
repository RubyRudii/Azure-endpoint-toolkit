function Connect-EndpointToolkit {
    <#
    .SYNOPSIS
        Connects to Microsoft Graph with the least-privilege scopes this toolkit needs.
    .DESCRIPTION
        Three ways to sign in:
          * Interactive (default) - delegated sign-in as you, read-only scopes unless -IncludeWriteScopes.
          * Certificate          - app-only sign-in with an app registration and a certificate in your store.
          * ManagedIdentity      - for Azure Automation, Functions or VMs with a managed identity.
        Requires the Microsoft.Graph.Authentication module.
    .EXAMPLE
        Connect-EndpointToolkit
    .EXAMPLE
        Connect-EndpointToolkit -TenantId contoso.onmicrosoft.com -IncludeWriteScopes
    .EXAMPLE
        Connect-EndpointToolkit -TenantId $tid -ClientId $appId -CertificateThumbprint $thumb
    .EXAMPLE
        Connect-EndpointToolkit -ManagedIdentity
    #>
    [CmdletBinding(DefaultParameterSetName = 'Interactive')]
    [OutputType([void])]
    param(
        [Parameter(ParameterSetName = 'Interactive')]
        [Parameter(Mandatory, ParameterSetName = 'Certificate')]
        [ValidateNotNullOrEmpty()]
        [string]$TenantId,

        [Parameter(ParameterSetName = 'Interactive')]
        [switch]$IncludeWriteScopes,

        [Parameter(Mandatory, ParameterSetName = 'Certificate')]
        [ValidateNotNullOrEmpty()]
        [string]$ClientId,

        [Parameter(Mandatory, ParameterSetName = 'Certificate')]
        [ValidateNotNullOrEmpty()]
        [string]$CertificateThumbprint,

        [Parameter(Mandatory, ParameterSetName = 'ManagedIdentity')]
        [switch]$ManagedIdentity
    )

    if (-not (Get-Module -ListAvailable -Name 'Microsoft.Graph.Authentication')) {
        throw "Microsoft.Graph.Authentication is not installed. Run: Install-Module Microsoft.Graph.Authentication -Scope CurrentUser"
    }

    $connectParams = @{ NoWelcome = $true; ErrorAction = 'Stop' }

    switch ($PSCmdlet.ParameterSetName) {
        'Interactive' {
            $scopes = @($script:ReadScopes)
            if ($IncludeWriteScopes) {
                $scopes += $script:WriteScopes
            }
            $connectParams.Scopes = $scopes
            if ($TenantId) {
                $connectParams.TenantId = $TenantId
            }
        }
        'Certificate' {
            $connectParams.TenantId = $TenantId
            $connectParams.ClientId = $ClientId
            $connectParams.CertificateThumbprint = $CertificateThumbprint
        }
        'ManagedIdentity' {
            $connectParams.Identity = $ManagedIdentity.IsPresent
        }
    }

    Connect-MgGraph @connectParams | Out-Null

    $context = Get-MgContext
    Write-Verbose ("Connected to tenant {0} as {1} ({2})" -f $context.TenantId, $context.Account, $context.AuthType)
}

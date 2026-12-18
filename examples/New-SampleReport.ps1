<#
.SYNOPSIS
    Builds sample reports from made-up devices, so you can see the output without an Intune tenant.
.DESCRIPTION
    Every device, user and serial number here is fake. Output goes to ./examples/output by default.
.EXAMPLE
    ./examples/New-SampleReport.ps1
#>
[CmdletBinding()]
param(
    [Parameter()]
    [string]$OutputDirectory = (Join-Path -Path $PSScriptRoot -ChildPath 'output'),

    [Parameter()]
    [ValidateRange(1, 5000)]
    [int]$DeviceCount = 24
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path -Path $PSScriptRoot -ChildPath '../src/EndpointToolkit/EndpointToolkit.psd1') -Force

$random = [System.Random]::new(42)
$platforms = @(
    @{ Os = 'Windows'; Prefix = 'LAB-WIN'; Version = '10.0.22631'; Model = 'Surface Laptop 5' }
    @{ Os = 'Windows'; Prefix = 'LAB-WIN'; Version = '10.0.19045'; Model = 'Latitude 7440' }
    @{ Os = 'macOS'; Prefix = 'LAB-MAC'; Version = '15.2'; Model = 'MacBook Air' }
    @{ Os = 'iOS'; Prefix = 'LAB-IOS'; Version = '18.2'; Model = 'iPhone 15' }
    @{ Os = 'Android'; Prefix = 'LAB-AND'; Version = '15'; Model = 'Pixel 8' }
)
$states = @('compliant', 'compliant', 'compliant', 'compliant', 'noncompliant', 'inGracePeriod')
$now = [datetime]::UtcNow

$devices = for ($i = 1; $i -le $DeviceCount; $i++) {
    $platform = $platforms[$random.Next($platforms.Count)]
    $days = if ($random.NextDouble() -lt 0.2) { $random.Next(91, 240) } else { $random.Next(0, 30) }
    $state = $states[$random.Next($states.Count)]

    [pscustomobject]@{
        DeviceName        = '{0}-{1:d3}' -f $platform.Prefix, $i
        UserPrincipalName = 'user{0:d2}@lab.example' -f $i
        OperatingSystem   = $platform.Os
        OSVersion         = $platform.Version
        ComplianceState   = $state
        IsEncrypted       = ($state -eq 'compliant') -or ($random.NextDouble() -lt 0.5)
        OwnerType         = if ($platform.Os -in 'iOS', 'Android' -and $random.NextDouble() -lt 0.5) { 'personal' } else { 'company' }
        Model             = $platform.Model
        SerialNumber      = 'DEMO{0:d6}' -f $random.Next(1000000)
        LastSyncDateTime  = $now.AddDays(-$days).AddMinutes(-$random.Next(1440))
        DaysSinceSync     = $days
        Id                = [guid]::new(([byte[]](1..16 | ForEach-Object { $random.Next(256) }))).ToString()
    }
}

$devices | Sort-Object ComplianceState, DeviceName |
    Export-ToolkitReport -Path (Join-Path $OutputDirectory 'sample-compliance.html') -Title 'Device compliance (sample data)'

$devices | Where-Object DaysSinceSync -GE 90 | Sort-Object DaysSinceSync -Descending |
    Export-ToolkitReport -Path (Join-Path $OutputDirectory 'sample-stale.csv')

$devices | Sort-Object IsEncrypted, DeviceName |
    Export-ToolkitReport -Path (Join-Path $OutputDirectory 'sample-encryption.html') -Title 'Encryption audit (sample data)' -SummaryProperty IsEncrypted

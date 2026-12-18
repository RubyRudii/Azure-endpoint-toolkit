#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }

BeforeAll {
    $manifest = Join-Path $PSScriptRoot '..' 'src' 'EndpointToolkit' 'EndpointToolkit.psd1'
    Import-Module $manifest -Force

    # Fake Graph managedDevice objects. Dates are relative to now so the tests never go stale.
    function New-FakeDevice {
        param(
            [string]$Name,
            [string]$Os = 'Windows',
            [string]$State = 'compliant',
            [bool]$Encrypted = $true,
            [object]$LastSync
        )
        [pscustomobject]@{
            id                     = [guid]::NewGuid().ToString()
            deviceName             = $Name
            userPrincipalName      = "$($Name.ToLower())@lab.test"
            operatingSystem        = $Os
            osVersion              = '1.0'
            complianceState        = $State
            isEncrypted            = $Encrypted
            managedDeviceOwnerType = 'company'
            model                  = 'Test model'
            serialNumber           = 'SN-' + $Name
            lastSyncDateTime       = $LastSync
        }
    }

    $now = [datetime]::UtcNow
    $script:fakeDevices = @(
        New-FakeDevice -Name 'WIN-FRESH' -LastSync $now.AddDays(-1).ToString('o')
        New-FakeDevice -Name 'WIN-OLD' -State 'noncompliant' -Encrypted $false -LastSync $now.AddDays(-120).ToString('o')
        New-FakeDevice -Name 'MAC-MID' -Os 'macOS' -State 'inGracePeriod' -LastSync $now.AddDays(-45)
        New-FakeDevice -Name 'IOS-NEVER' -Os 'iOS' -LastSync '0001-01-01T00:00:00Z'
    )
}

AfterAll {
    Remove-Module EndpointToolkit -Force -ErrorAction SilentlyContinue
}

Describe 'Module surface' {
    It 'exports exactly the public functions' {
        $expected = @(
            'Connect-EndpointToolkit', 'Export-ToolkitReport', 'Find-StaleDevice',
            'Get-DeviceComplianceReport', 'Get-EncryptionAudit', 'Invoke-DeviceRetire'
        )
        (Get-Command -Module EndpointToolkit).Name | Sort-Object | Should -Be ($expected | Sort-Object)
    }

    It 'has comment-based help with a synopsis and an example for <_>' -ForEach @(
        'Connect-EndpointToolkit', 'Export-ToolkitReport', 'Find-StaleDevice',
        'Get-DeviceComplianceReport', 'Get-EncryptionAudit', 'Invoke-DeviceRetire'
    ) {
        $help = Get-Help $_ -Full
        $help.Synopsis | Should -Not -BeNullOrEmpty
        $help.Examples.Example.Count | Should -BeGreaterThan 0
    }
}

Describe 'ConvertTo-UtcDateTime' {
    It 'treats the Graph "never synced" date as null' {
        InModuleScope EndpointToolkit { ConvertTo-UtcDateTime -Value '0001-01-01T00:00:00Z' } | Should -BeNullOrEmpty
    }

    It 'parses ISO 8601 strings as UTC' {
        $result = InModuleScope EndpointToolkit { ConvertTo-UtcDateTime -Value '2026-03-01T12:30:00Z' }
        $result.Kind | Should -Be ([System.DateTimeKind]::Utc)
        $result.Hour | Should -Be 12
    }

    It 'accepts DateTime values' {
        $result = InModuleScope EndpointToolkit { ConvertTo-UtcDateTime -Value ([datetime]::new(2026, 3, 1, 12, 0, 0, [System.DateTimeKind]::Utc)) }
        $result.Day | Should -Be 1
    }
}

Describe 'Invoke-GraphPagedRequest' {
    It 'follows @odata.nextLink across pages' {
        InModuleScope EndpointToolkit {
            Mock Invoke-MgGraphRequest -ParameterFilter { $Uri -notmatch 'skiptoken' } -MockWith {
                [pscustomobject]@{ value = @(1, 2); '@odata.nextLink' = 'https://graph.microsoft.com/v1.0/x?$skiptoken=p2' }
            }
            Mock Invoke-MgGraphRequest -ParameterFilter { $Uri -match 'skiptoken' } -MockWith {
                [pscustomobject]@{ value = @(3) }
            }

            $items = @(Invoke-GraphPagedRequest -Uri 'https://graph.microsoft.com/v1.0/x')
            $items | Should -Be @(1, 2, 3)
            Should -Invoke Invoke-MgGraphRequest -Times 2 -Exactly
        }
    } -Skip:(-not (Get-Command Invoke-MgGraphRequest -ErrorAction SilentlyContinue))
}

Describe 'Reports' {
    BeforeAll {
        Mock -ModuleName EndpointToolkit Invoke-GraphPagedRequest { $script:fakeDevices }
    }

    Context 'Get-DeviceComplianceReport' {
        It 'returns every device' {
            @(Get-DeviceComplianceReport).Count | Should -Be 4
        }

        It '-NonCompliantOnly drops compliant devices' {
            $names = (Get-DeviceComplianceReport -NonCompliantOnly).DeviceName
            $names | Should -Contain 'WIN-OLD'
            $names | Should -Contain 'MAC-MID'
            $names | Should -Not -Contain 'WIN-FRESH'
        }

        It '-OperatingSystem filters by platform' {
            (Get-DeviceComplianceReport -OperatingSystem macOS).DeviceName | Should -Be 'MAC-MID'
        }

        It 'works out days since last sync' {
            (Get-DeviceComplianceReport | Where-Object DeviceName -EQ 'WIN-OLD').DaysSinceSync | Should -BeIn 119, 120
        }
    }

    Context 'Find-StaleDevice' {
        It 'uses 90 days by default and includes never-synced devices' {
            $names = (Find-StaleDevice).DeviceName
            $names | Should -Contain 'WIN-OLD'
            $names | Should -Contain 'IOS-NEVER'
            $names | Should -Not -Contain 'MAC-MID'
        }

        It 'honours -DaysInactive' {
            (Find-StaleDevice -DaysInactive 30 -ExcludeNeverSynced).DeviceName | Should -Be @('WIN-OLD', 'MAC-MID')
        }

        It '-ExcludeNeverSynced drops devices that never checked in' {
            (Find-StaleDevice -ExcludeNeverSynced).DeviceName | Should -Not -Contain 'IOS-NEVER'
        }

        It 'rejects nonsense thresholds' {
            { Find-StaleDevice -DaysInactive 0 } | Should -Throw
        }
    }

    Context 'Get-EncryptionAudit' {
        It '-UnencryptedOnly returns only unencrypted devices' {
            (Get-EncryptionAudit -UnencryptedOnly).DeviceName | Should -Be 'WIN-OLD'
        }
    }
}

Describe 'Invoke-DeviceRetire' {
    BeforeAll {
        Mock -ModuleName EndpointToolkit Invoke-MgGraphRequest { }
        $script:target = [pscustomobject]@{ Id = '22222222-2222-2222-2222-222222222222'; DeviceName = 'WIN-OLD' }
    }

    It 'does not call Graph with -WhatIf' {
        $script:target | Invoke-DeviceRetire -WhatIf
        Should -Invoke -ModuleName EndpointToolkit Invoke-MgGraphRequest -Times 0 -Exactly
    }

    It 'POSTs the retire action when confirmed' {
        $result = $script:target | Invoke-DeviceRetire -Confirm:$false
        $result.Status | Should -Be 'Requested'
        Should -Invoke -ModuleName EndpointToolkit Invoke-MgGraphRequest -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'POST' -and $Uri -like '*/managedDevices/22222222-2222-2222-2222-222222222222/retire'
        }
    }

    It 'rejects IDs that are not GUIDs' {
        { Invoke-DeviceRetire -Id 'not-a-guid' -Confirm:$false } | Should -Throw
    }
} -Skip:(-not (Get-Command Invoke-MgGraphRequest -ErrorAction SilentlyContinue))

Describe 'Export-ToolkitReport' {
    BeforeAll {
        $script:rows = @(
            [pscustomobject]@{ DeviceName = 'A'; ComplianceState = 'compliant'; LastSyncDateTime = [datetime]::new(2026, 1, 2, 3, 4, 5, [System.DateTimeKind]::Utc) }
            [pscustomobject]@{ DeviceName = '<script>alert(1)</script>'; ComplianceState = 'noncompliant'; LastSyncDateTime = $null }
        )
    }

    It 'writes CSV with ISO 8601 dates' {
        $file = $script:rows | Export-ToolkitReport -Path (Join-Path $TestDrive 'r.csv')
        $csv = Import-Csv $file.FullName
        $csv.Count | Should -Be 2
        $csv[0].LastSyncDateTime | Should -Be '2026-01-02T03:04:05Z'
    }

    It 'writes valid JSON' {
        $file = $script:rows | Export-ToolkitReport -Path (Join-Path $TestDrive 'r.json')
        (Get-Content $file.FullName -Raw | ConvertFrom-Json).Count | Should -Be 2
    }

    It 'HTML-encodes values' {
        $file = $script:rows | Export-ToolkitReport -Path (Join-Path $TestDrive 'r.html')
        $html = Get-Content $file.FullName -Raw
        $html | Should -Match '&lt;script&gt;alert\(1\)&lt;/script&gt;'
        $html | Should -Not -Match '<script>alert\(1\)</script>'
    }

    It 'writes an HTML report even with no rows' {
        $file = @() | Export-ToolkitReport -Path (Join-Path $TestDrive 'empty.html')
        Get-Content $file.FullName -Raw | Should -Match 'No records matched'
    }

    It 'refuses an unknown extension without -Format' {
        { $script:rows | Export-ToolkitReport -Path (Join-Path $TestDrive 'r.txt') } | Should -Throw
    }
}

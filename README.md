# azure-endpoint-toolkit

[![CI](https://github.com/RubyRudii/azure-endpoint-toolkit/actions/workflows/ci.yml/badge.svg)](https://github.com/RubyRudii/azure-endpoint-toolkit/actions/workflows/ci.yml)
![PowerShell 7.2+](https://img.shields.io/badge/PowerShell-7.2%2B-5391FE?logo=powershell&logoColor=white)
![Microsoft Graph](https://img.shields.io/badge/Microsoft%20Graph-v1.0-0078D4)
![Bicep](https://img.shields.io/badge/IaC-Bicep-0078D4?logo=microsoftazure&logoColor=white)
![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)

A PowerShell toolkit for Intune endpoint reporting through Microsoft Graph, plus a Bicep lab that runs it on a daily schedule in Azure Automation with a managed identity.

It answers the questions an endpoint admin gets asked every week:

- **Which devices are out of compliance?**
- **Which devices haven't checked in for 90 days?**
- **Which devices aren't encrypted?**

Results come out as CSV, JSON, or a single-file HTML report you can attach to a ticket.

![Sample compliance report](docs/images/sample-compliance-report.png)

> The screenshot uses made-up data from [`examples/New-SampleReport.ps1`](examples/New-SampleReport.ps1). Every device, user and serial number in it is fake.

## How to try it

Pick how far you want to go. Levels 1 and 2 need no Microsoft account, Azure subscription or Intune tenant.

### Level 1: See the output (about 2 minutes)

Requires [PowerShell 7.2+](https://learn.microsoft.com/powershell/scripting/install/installing-powershell).

```powershell
git clone https://github.com/RubyRudii/azure-endpoint-toolkit.git
cd azure-endpoint-toolkit
./examples/New-SampleReport.ps1
```

Open `examples/output/sample-compliance.html` in a browser. Reports are built from 24 fake devices.

### Level 2: Run the tests (about 5 minutes)

The tests fake Microsoft Graph's responses, so no tenant is needed.

```powershell
Install-Module Pester -MinimumVersion 5.5.0 -Scope CurrentUser
Install-Module PSScriptAnalyzer -Scope CurrentUser
Install-Module Microsoft.Graph.Authentication -Scope CurrentUser

Invoke-Pester ./tests -Output Detailed
Invoke-ScriptAnalyzer -Path ./src -Recurse -Settings ./PSScriptAnalyzerSettings.psd1
```

GitHub Actions runs the same checks on every push. See the CI badge above.

### Level 3: Run it against real Intune (about an hour)

> **Use a test tenant, never a work tenant.**

1. **Get a test tenant.** The [Microsoft Intune free trial](https://learn.microsoft.com/en-us/mem/intune-service/fundamentals/free-trial-sign-up) lasts 30 days. It asks for a card for verification and turns into a paid subscription unless you cancel before it ends, so set a reminder.
2. **Enroll a device or two** (a spare phone with the Company Portal app, or a Windows VM). With no enrolled devices, every report comes back empty.
3. **Run the reports:**

   ```powershell
   Import-Module ./src/EndpointToolkit/EndpointToolkit.psd1
   Connect-EndpointToolkit                    # sign in as the trial admin, read-only scopes
   Get-DeviceComplianceReport | Export-ToolkitReport -Path ./reports/compliance.html
   Get-EncryptionAudit | Export-ToolkitReport -Path ./reports/encryption.html -SummaryProperty IsEncrypted
   Find-StaleDevice -DaysInactive 1           # a low number so your test device shows up
   ```

4. **Try the retire command safely.** `-WhatIf` shows what would happen and changes nothing:

   ```powershell
   Find-StaleDevice -DaysInactive 1 | Invoke-DeviceRetire -WhatIf
   ```

5. **Optional: scheduled reports in Azure.** Needs an Azure subscription. Follow [Scheduled reporting in Azure](#scheduled-reporting-in-azure-bicep-lab) below, start the runbook once by hand in the portal, then check the output in Log Analytics. When you're done, delete the resource group so nothing keeps billing:

   ```bash
   az group delete --name rg-endpoint-toolkit-lab --yes
   ```

---

## Design principles

| Principle | What it means here |
|---|---|
| **Read-first** | Every reporting command is read-only. The one destructive command (`Invoke-DeviceRetire`) is separate, supports `-WhatIf`, and prompts before every device. |
| **Least privilege** | Reporting needs only `DeviceManagementManagedDevices.Read.All`. Write scopes are opt-in with `-IncludeWriteScopes`. |
| **No secrets** | Scheduled runs use a system-assigned managed identity. The Automation account has local auth disabled. |
| **Lightweight** | Depends only on `Microsoft.Graph.Authentication`, not the full Graph SDK, and handles Graph paging itself. |
| **Tested** | Pester tests mock Graph, so CI runs without a tenant. PSScriptAnalyzer and Bicep lint run on every push. |

## Commands

| Command | What it does | Changes anything? |
|---|---|---|
| `Connect-EndpointToolkit` | Signs in to Graph (interactive, certificate, or managed identity) with least-privilege scopes | No |
| `Get-DeviceComplianceReport` | All managed devices with compliance state. `-NonCompliantOnly`, `-OperatingSystem` | No |
| `Find-StaleDevice` | Devices with no check-in for `-DaysInactive` days (default 90), including never-synced ones | No |
| `Get-EncryptionAudit` | Disk encryption status per device. `-UnencryptedOnly` | No |
| `Export-ToolkitReport` | Saves any of the above to `.csv`, `.json`, or `.html` | Writes a local file |
| `Invoke-DeviceRetire` | Sends the Intune **retire** action. `-WhatIf` supported, confirms every device | **Yes** |

## Quick start

```powershell
# 1. Prerequisites
Install-Module Microsoft.Graph.Authentication -Scope CurrentUser

# 2. Load the module from the repo
git clone https://github.com/RubyRudii/azure-endpoint-toolkit.git
cd azure-endpoint-toolkit
Import-Module ./src/EndpointToolkit/EndpointToolkit.psd1

# 3. Sign in (read-only scopes)
Connect-EndpointToolkit

# 4. Run reports
Get-DeviceComplianceReport -NonCompliantOnly | Export-ToolkitReport -Path ./reports/noncompliant.html
Find-StaleDevice -DaysInactive 90             | Export-ToolkitReport -Path ./reports/stale.csv
Get-EncryptionAudit -UnencryptedOnly          | Export-ToolkitReport -Path ./reports/unencrypted.html -SummaryProperty OperatingSystem
```

No tenant handy? Preview the output with fake data:

```powershell
./examples/New-SampleReport.ps1   # writes to ./examples/output
```

### Cleaning up stale devices (carefully)

```powershell
Connect-EndpointToolkit -IncludeWriteScopes

# Dry run first: shows what would happen and calls nothing
Find-StaleDevice -DaysInactive 180 -ExcludeNeverSynced | Invoke-DeviceRetire -WhatIf

# Then for real: PowerShell asks before each device
Find-StaleDevice -DaysInactive 180 -ExcludeNeverSynced | Invoke-DeviceRetire
```

Retire removes company data, apps and profiles and stops managing the device. It does **not** factory-reset it.

## Graph permissions

| Scenario | Permission | Type |
|---|---|---|
| All reports | `DeviceManagementManagedDevices.Read.All` | Delegated or Application |
| `Invoke-DeviceRetire` | `DeviceManagementManagedDevices.PrivilegedOperations.All` | Delegated or Application |
| Running `infra/Grant-GraphPermission.ps1` | `Application.Read.All`, `AppRoleAssignment.ReadWrite.All` | Delegated (admin) |

## Scheduled reporting in Azure (Bicep lab)

`infra/main.bicep` deploys:

```
Resource group
├── Log Analytics workspace
└── Automation account (system-assigned managed identity, local auth disabled)
    ├── PowerShell 7.2 module: Microsoft.Graph.Authentication
    ├── Runbook: Invoke-ComplianceReport  (imported from this repo)
    ├── Schedule: daily
    └── Diagnostic settings → JobLogs + JobStreams to Log Analytics
```

```bash
az group create --name rg-endpoint-toolkit-lab --location eastus
az deployment group create \
  --resource-group rg-endpoint-toolkit-lab \
  --name endpoint-toolkit-lab \
  --parameters infra/main.bicepparam
```

Then give the managed identity read access to Intune data (managed identities can't be granted Graph permissions in the portal):

```powershell
$principalId = az deployment group show -g rg-endpoint-toolkit-lab -n endpoint-toolkit-lab `
  --query properties.outputs.managedIdentityObjectId.value -o tsv

./infra/Grant-GraphPermission.ps1 -ManagedIdentityObjectId $principalId -WhatIf
./infra/Grant-GraphPermission.ps1 -ManagedIdentityObjectId $principalId
```

Each run writes a JSON summary (totals, compliance by state, unencrypted, stale and never-synced counts) to the job output, which lands in Log Analytics:

```kusto
AzureDiagnostics
| where ResourceProvider == "MICROSOFT.AUTOMATION" and Category == "JobStreams"
| where RunbookName_s == "Invoke-ComplianceReport" and StreamType_s == "Output"
| project TimeGenerated, Summary = parse_json(ResultDescription)
| order by TimeGenerated desc
```

> **Note:** The lab pins `Microsoft.Graph.Authentication` to 2.25.0 (`graphModuleVersion`). Later versions depend on .NET 8 and fail to sign in on Automation's PowerShell 7.2 runtime, which runs on .NET 6.

> **Note:** Automation job schedules can't be updated in place. To redeploy with a changed schedule, delete the existing job schedule in the Automation account first.

## Repository layout

```
.
├── src/EndpointToolkit/      PowerShell module (Public/ = exported, Private/ = helpers)
├── runbooks/                 Self-contained Azure Automation runbook
├── infra/                    Bicep template, parameters, Graph permission script
├── examples/                 Sample report generator (fake data)
├── tests/                    Pester 5 tests (Graph is mocked)
└── .github/workflows/ci.yml  PSScriptAnalyzer + Pester + Bicep lint
```

## Running the checks locally

```powershell
Install-Module Pester -MinimumVersion 5.5.0 -Scope CurrentUser
Install-Module PSScriptAnalyzer -Scope CurrentUser

Invoke-ScriptAnalyzer -Path ./src -Recurse -Settings ./PSScriptAnalyzerSettings.psd1
Invoke-Pester ./tests -Output Detailed
```

```bash
az bicep build --file infra/main.bicep
```

## Roadmap

- [ ] App deployment status report (install failures by app)
- [ ] Windows Update ring and feature update status
- [ ] Send the daily summary to a Teams channel
- [ ] Custom Log Analytics table via the Logs Ingestion API

## Disclaimer

Built and tested against a personal lab tenant. Try it in a test tenant before pointing it at production, and run anything destructive with `-WhatIf` first.

## License

[MIT](LICENSE)

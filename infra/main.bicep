// Lab environment for azure-endpoint-toolkit.
// Deploys a Log Analytics workspace and an Azure Automation account (system-assigned managed identity)
// that runs the compliance report runbook every day and ships job output to Log Analytics.

targetScope = 'resourceGroup'

@description('Short prefix used in resource names.')
@minLength(2)
@maxLength(10)
param namePrefix string = 'ept'

@description('Azure region. Defaults to the resource group location.')
param location string = resourceGroup().location

@description('How long Log Analytics keeps data, in days.')
@minValue(30)
@maxValue(730)
param logRetentionDays int = 30

@description('Raw URL of the runbook script that Automation imports.')
param runbookUri string = 'https://raw.githubusercontent.com/RubyRudii/azure-endpoint-toolkit/main/runbooks/Invoke-ComplianceReport.ps1'

@description('Microsoft.Graph.Authentication version for the PowerShell 7.2 runtime. Versions after 2.25.0 depend on .NET 8 and fail to sign in on the 7.2 (.NET 6) runtime.')
param graphModuleVersion string = '2.25.0'

@description('Days without a check-in before a device counts as stale in the daily report.')
@minValue(1)
param staleAfterDays int = 90

@description('First run of the daily schedule (ISO 8601). Must be at least 5 minutes in the future.')
param scheduleStartTime string = dateTimeAdd(utcNow(), 'PT1H')

@description('Tags applied to every resource.')
param tags object = {
  project: 'azure-endpoint-toolkit'
  environment: 'lab'
}

var suffix = take(uniqueString(resourceGroup().id), 6)

resource workspace 'Microsoft.OperationalInsights/workspaces@2023-09-01' = {
  name: '${namePrefix}-law-${suffix}'
  location: location
  tags: tags
  properties: {
    sku: {
      name: 'PerGB2018'
    }
    retentionInDays: logRetentionDays
  }
}

resource automation 'Microsoft.Automation/automationAccounts@2023-11-01' = {
  name: '${namePrefix}-aa-${suffix}'
  location: location
  tags: tags
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    sku: {
      name: 'Basic'
    }
    // Managed identity only: no Run As accounts or shared keys.
    disableLocalAuth: true
    publicNetworkAccess: true
  }
}

resource graphAuthModule 'Microsoft.Automation/automationAccounts/powerShell72Modules@2023-11-01' = {
  parent: automation
  name: 'Microsoft.Graph.Authentication'
  properties: {
    contentLink: {
      uri: 'https://www.powershellgallery.com/api/v2/package/Microsoft.Graph.Authentication/${graphModuleVersion}'
    }
  }
}

resource runbook 'Microsoft.Automation/automationAccounts/runbooks@2023-11-01' = {
  parent: automation
  name: 'Invoke-ComplianceReport'
  location: location
  tags: tags
  properties: {
    runbookType: 'PowerShell72'
    description: 'Daily Intune compliance, encryption and stale-device summary.'
    logProgress: false
    logVerbose: false
    publishContentLink: {
      uri: runbookUri
    }
  }
}

resource schedule 'Microsoft.Automation/automationAccounts/schedules@2023-11-01' = {
  parent: automation
  name: 'daily-compliance-report'
  properties: {
    frequency: 'Day'
    interval: 1
    startTime: scheduleStartTime
  }
}

resource jobSchedule 'Microsoft.Automation/automationAccounts/jobSchedules@2023-11-01' = {
  parent: automation
  name: guid(automation.id, runbook.name, schedule.name)
  properties: {
    runbook: {
      name: runbook.name
    }
    schedule: {
      name: schedule.name
    }
    parameters: {
      StaleAfterDays: string(staleAfterDays)
    }
  }
  dependsOn: [
    graphAuthModule
  ]
}

resource automationDiagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = {
  name: 'send-to-log-analytics'
  scope: automation
  properties: {
    workspaceId: workspace.id
    logs: [
      {
        category: 'JobLogs'
        enabled: true
      }
      {
        category: 'JobStreams'
        enabled: true
      }
    ]
    metrics: [
      {
        category: 'AllMetrics'
        enabled: true
      }
    ]
  }
}

@description('Name of the Automation account.')
output automationAccountName string = automation.name

@description('Object ID of the managed identity. Pass this to infra/Grant-GraphPermission.ps1.')
output managedIdentityObjectId string = automation.identity.principalId

@description('Resource ID of the Log Analytics workspace.')
output workspaceId string = workspace.id

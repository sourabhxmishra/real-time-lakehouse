// ── Unity Catalog access to our ADLS (for serverless compute) ────
// Creates a Databricks Access Connector (managed identity) and grants it
// Storage Blob Data Contributor on the lake, so UC external locations can
// read/write our bronze/silver/gold/checkpoints containers without keys.
targetScope = 'resourceGroup'

@description('Azure region')
param location string = resourceGroup().location

@description('Existing ADLS Gen2 account name')
param storageAccountName string

resource accessConnector 'Microsoft.Databricks/accessConnectors@2024-05-01' = {
  name: 'ac-rtlh-dev'
  location: location
  identity: {
    type: 'SystemAssigned'
  }
}

resource sa 'Microsoft.Storage/storageAccounts@2023-05-01' existing = {
  name: storageAccountName
}

// Storage Blob Data Contributor
var blobContributorRoleId = 'ba92f5b4-2d11-453d-a403-e96b0029c9fe'

resource roleAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(sa.id, accessConnector.id, blobContributorRoleId)
  scope: sa
  properties: {
    principalId: accessConnector.identity.principalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', blobContributorRoleId)
  }
}

output accessConnectorId string = accessConnector.id

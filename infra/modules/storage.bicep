@description('Short prefix used to build a globally unique storage account name')
param namePrefix string

@description('Azure region')
param location string

// Storage account names: 3-24 chars, lowercase letters + digits only.
var storageAccountName = toLower('${namePrefix}${uniqueString(resourceGroup().id)}')

resource sa 'Microsoft.Storage/storageAccounts@2023-05-01' = {
  name: storageAccountName
  location: location
  sku: {
    name: 'Standard_LRS'
  }
  kind: 'StorageV2'
  properties: {
    isHnsEnabled: true // ADLS Gen2 (hierarchical namespace) — required for Delta medallion
    minimumTlsVersion: 'TLS1_2'
    supportsHttpsTrafficOnly: true
    allowBlobPublicAccess: false
  }
}

resource blobService 'Microsoft.Storage/storageAccounts/blobServices@2023-05-01' = {
  parent: sa
  name: 'default'
}

// Medallion layers + streaming checkpoint store
resource containers 'Microsoft.Storage/storageAccounts/blobServices/containers@2023-05-01' = [
  for name in [
    'bronze'
    'silver'
    'gold'
    'checkpoints'
  ]: {
    parent: blobService
    name: name
  }
]

output storageAccountName string = sa.name
output dfsEndpoint string = sa.properties.primaryEndpoints.dfs

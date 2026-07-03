targetScope = 'resourceGroup'

@description('Environment suffix: dev | test | prod')
@allowed([
  'dev'
  'test'
  'prod'
])
param env string = 'dev'

@description('Azure region for all resources')
param location string = resourceGroup().location

// ── Data Lake (medallion storage) ────────────────────────────────
module storage 'modules/storage.bicep' = {
  name: 'storage'
  params: {
    namePrefix: 'rtlh${env}'
    location: location
  }
}

output storageAccountName string = storage.outputs.storageAccountName
output dfsEndpoint string = storage.outputs.dfsEndpoint

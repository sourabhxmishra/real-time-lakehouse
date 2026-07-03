// ── Azure Databricks workspace ───────────────────────────────────
// The WORKSPACE is free — only running clusters cost money. Deploy on-demand
// with scripts/databricks-up.ps1; use a small auto-terminating cluster at go-live.
targetScope = 'resourceGroup'

@description('Azure region')
param location string = resourceGroup().location

@description('Environment suffix: dev | test | prod')
param env string = 'dev'

var workspaceName = 'dbw-rtlh-${env}'
var managedRgName = '${resourceGroup().name}-dbw-managed'

resource databricks 'Microsoft.Databricks/workspaces@2024-05-01' = {
  name: workspaceName
  location: location
  sku: {
    name: 'premium' // Standard SKU is deprecated; Premium adds secret ACLs / RBAC
  }
  properties: {
    managedResourceGroupId: subscriptionResourceId('Microsoft.Resources/resourceGroups', managedRgName)
  }
}

output workspaceName string = databricks.name
output workspaceUrl string = databricks.properties.workspaceUrl

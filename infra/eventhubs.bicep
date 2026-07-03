// ── Event Hubs (streaming source) ────────────────────────────────
// ON-DEMAND: deploy with scripts/eventhubs-up.ps1 only when running a demo,
// then scripts/eventhubs-down.ps1 to stop cost. Not part of main.bicep on purpose.
targetScope = 'resourceGroup'

@description('Azure region')
param location string = resourceGroup().location

@description('Environment suffix: dev | test | prod')
param env string = 'dev'

@description('Object ID of the signed-in user to grant Event Hubs data roles (AAD auth, no secrets). Empty = skip.')
param senderPrincipalId string = ''

var namespaceName = 'ehns-rtlh-${env}-${uniqueString(resourceGroup().id)}'

resource ns 'Microsoft.EventHub/namespaces@2024-01-01' = {
  name: namespaceName
  location: location
  sku: {
    name: 'Standard'
    tier: 'Standard'
    capacity: 1
  }
  properties: {
    minimumTlsVersion: '1.2'
  }
}

resource hub 'Microsoft.EventHub/namespaces/eventhubs@2024-01-01' = {
  parent: ns
  name: 'events'
  properties: {
    partitionCount: 4
    messageRetentionInDays: 1
  }
}

resource consumerGroup 'Microsoft.EventHub/namespaces/eventhubs/consumergroups@2024-01-01' = {
  parent: hub
  name: 'databricks'
}

// Optional send-only SAS rule (fallback if not using AAD auth)
resource sendRule 'Microsoft.EventHub/namespaces/eventhubs/authorizationRules@2024-01-01' = {
  parent: hub
  name: 'producer'
  properties: {
    rights: [
      'Send'
    ]
  }
}

// Listen-only SAS rule — used by Databricks (Kafka endpoint) to consume the stream
resource listenRule 'Microsoft.EventHub/namespaces/eventhubs/authorizationRules@2024-01-01' = {
  parent: hub
  name: 'consumer'
  properties: {
    rights: [
      'Listen'
    ]
  }
}

// AAD data-plane roles (preferred: no secrets) — assigned to the signed-in user when provided
var dataSenderRoleId = '2b629674-e913-4c01-ae53-ef4638d8f975' // Azure Event Hubs Data Sender
var dataReceiverRoleId = 'a638d3c7-ab3a-418d-83e6-5f17a39d4fde' // Azure Event Hubs Data Receiver

resource senderAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (!empty(senderPrincipalId)) {
  name: guid(ns.id, senderPrincipalId, dataSenderRoleId)
  scope: ns
  properties: {
    principalId: senderPrincipalId
    principalType: 'User'
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', dataSenderRoleId)
  }
}

resource receiverAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (!empty(senderPrincipalId)) {
  name: guid(ns.id, senderPrincipalId, dataReceiverRoleId)
  scope: ns
  properties: {
    principalId: senderPrincipalId
    principalType: 'User'
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', dataReceiverRoleId)
  }
}

output namespaceName string = ns.name
output eventHubName string = hub.name
output consumerGroup string = consumerGroup.name
output fullyQualifiedNamespace string = '${ns.name}.servicebus.windows.net'

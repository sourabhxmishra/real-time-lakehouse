# Deploy Event Hubs ON-DEMAND. Run ONLY when you need the live stream,
# then run eventhubs-down.ps1 to stop cost. Storage/data is never touched.
param(
    [string]$ResourceGroup = "rg-rtlakehouse-dev",
    [string]$Location = "eastus2"
)
$ErrorActionPreference = "Stop"

# --- Safety: never deploy under the corporate identity ---
$acct = az account show --query "{user:user.name, sub:name}" -o json | ConvertFrom-Json
if ($acct.user -like "v-*" -or $acct.user -like "*@microsoft.com") {
    throw "Refusing to deploy: active account '$($acct.user)' looks corporate. Run 'az login' with your personal account first."
}
Write-Host "Deploying Event Hubs as $($acct.user) into $ResourceGroup ..." -ForegroundColor Cyan

# Grant AAD data roles to the signed-in user (no secrets). Empty = fall back to conn-string.
$principalId = az ad signed-in-user show --query id -o tsv 2>$null
if (-not $principalId) {
    Write-Warning "Could not resolve signed-in user objectId; deploying without AAD role assignment (use a connection string)."
    $principalId = ""
}

$bicep = Join-Path $PSScriptRoot "..\infra\eventhubs.bicep"
$outputs = az deployment group create -g $ResourceGroup -f $bicep `
    -p location=$Location senderPrincipalId=$principalId `
    --query "properties.outputs" -o json | ConvertFrom-Json

$fqns = $outputs.fullyQualifiedNamespace.value
$hub = $outputs.eventHubName.value
Write-Host "`nEvent Hubs ready:" -ForegroundColor Green
Write-Host "  FQNS = $fqns"
Write-Host "  Hub  = $hub"
Write-Host "`nRun the producer (AAD auth):"
Write-Host "  python producer/synthetic_producer.py --fqns $fqns --eps 50 --seconds 120"
Write-Host "`n(If AAD role hasn't propagated, get a connection string instead:)"
Write-Host "  az eventhubs eventhub authorization-rule keys list -g $ResourceGroup --namespace-name $($outputs.namespaceName.value) --eventhub-name $hub -n producer --query primaryConnectionString -o tsv"
Write-Host "`nWhen done: scripts/eventhubs-down.ps1" -ForegroundColor Yellow

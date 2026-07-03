# Delete the Databricks workspace (and its managed resource group) to keep things tidy.
# Clusters are the only cost; deleting the workspace guarantees nothing is left running.
param(
    [string]$ResourceGroup = "rg-rtlakehouse-dev"
)
$ErrorActionPreference = "Stop"

$workspaces = az resource list -g $ResourceGroup --resource-type "Microsoft.Databricks/workspaces" --query "[].name" -o tsv
if (-not $workspaces) {
    Write-Host "No Databricks workspace in $ResourceGroup. Nothing to delete." -ForegroundColor Yellow
    return
}
foreach ($w in $workspaces) {
    Write-Host "Deleting Databricks workspace '$w' ..." -ForegroundColor Cyan
    az resource delete -g $ResourceGroup --name $w --resource-type "Microsoft.Databricks/workspaces"
}
Write-Host "Databricks workspace deleted." -ForegroundColor Green

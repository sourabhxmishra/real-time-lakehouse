# Deploy the Databricks WORKSPACE on-demand (free; only clusters cost money).
# Create a small auto-terminating cluster inside the workspace at go-live, and stop it when idle.
param(
    [string]$ResourceGroup = "rg-rtlakehouse-dev",
    [string]$Location = "eastus2"
)
$ErrorActionPreference = "Stop"

# --- Safety: never deploy under the corporate identity ---
$acct = az account show --query "{user:user.name}" -o json | ConvertFrom-Json
if ($acct.user -like "v-*" -or $acct.user -like "*@microsoft.com") {
    throw "Refusing to deploy: active account '$($acct.user)' looks corporate. Run 'az login' with your personal account first."
}

$bicep = Join-Path $PSScriptRoot "..\infra\databricks.bicep"
$out = az deployment group create -g $ResourceGroup -f $bicep -p location=$Location `
    --query "properties.outputs" -o json | ConvertFrom-Json

Write-Host "`nDatabricks workspace ready:" -ForegroundColor Green
Write-Host "  https://$($out.workspaceUrl.value)"
Write-Host "`nNext: open the workspace, create a SMALL single-node cluster with auto-terminate (~15 min),"
Write-Host "import src/streaming/*.py, create secret scope 'rtlh' (adls_account_key, eh_listen_conn), then run bronze/silver/gold."

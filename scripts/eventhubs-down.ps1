# Tear down Event Hubs to STOP cost. Storage / Delta data is untouched.
param(
    [string]$ResourceGroup = "rg-rtlakehouse-dev"
)
$ErrorActionPreference = "Stop"

$namespaces = az eventhubs namespace list -g $ResourceGroup --query "[].name" -o tsv
if (-not $namespaces) {
    Write-Host "No Event Hubs namespace found in $ResourceGroup. Nothing to delete." -ForegroundColor Yellow
    return
}
foreach ($n in $namespaces) {
    Write-Host "Deleting Event Hubs namespace '$n' ..." -ForegroundColor Cyan
    az eventhubs namespace delete -g $ResourceGroup -n $n
}
Write-Host "Event Hubs deleted. Metered cost stopped." -ForegroundColor Green

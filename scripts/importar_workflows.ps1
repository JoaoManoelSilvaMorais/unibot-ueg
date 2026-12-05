<#
.SYNOPSIS
    Sincroniza os workflows versionados da pasta workflows/ para dentro do container n8n local.
.DESCRIPTION
    Use apos dar 'git pull' para trazer alteracoes feitas por outros desenvolvedores.
#>

param(
    [string]$Container = "unibot-ueg-n8n-1"
)

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)

Write-Host "Importando workflows de workflows/ para $Container..." -ForegroundColor Yellow
docker exec $Container sh -c "rm -rf /tmp/unibot_import && mkdir -p /tmp/unibot_import"
docker cp (Join-Path $Root "workflows\.") "${Container}:/tmp/unibot_import/"
docker exec $Container n8n import:workflow --separate --input=/tmp/unibot_import
docker exec $Container sh -c "rm -rf /tmp/unibot_import"

Write-Host "Workflows atualizados! Recarregue http://localhost:5678 e reconfira sua credencial de IA no no do LLM." -ForegroundColor Green

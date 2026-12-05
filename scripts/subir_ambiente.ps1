<#
.SYNOPSIS
    Inicializa o ambiente pronto para uso do UniBOT (UEG) no Windows — sem chaves de API nem login de WhatsApp.
.DESCRIPTION
    1. Cria .env a partir de .env.example (se ainda nao existir).
    2. Restaura a instancia limpa pre-configurada (seed\n8n_data_clean.tar.gz) no volume unibot-ueg_n8n_data:
       - Data Table "Base Conhecimento UEG" ja criada e populada (1.690 trechos)
       - Workflows "Sincronizar Base UEG" (Drive 6h) e "Consultar Base UEG" publicados e vinculados
       - Workflow "WhatsApp" pronto (pausado, sem chave de IA)
       - Community node "n8n-nodes-waha" ja instalado
       - Credenciais locais (Redis + WAHA) ja vinculadas — ZERO chaves LLM, ZERO login pessoal, ZERO WhatsApp
    3. Sobe Redis, WAHA (limpo, sem sessao) e n8n via Docker Compose.
.PARAMETER ComposeFile
    Arquivo docker-compose a usar (padrao: docker-compose.yml).
.PARAMETER ResetarBase
    Sobrescreve o volume unibot-ueg_n8n_data com o seed limpo mesmo se o volume ja existir.
#>

param(
    [string]$ComposeFile = "docker-compose.yml",
    [switch]$ResetarBase
)

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$ComposePath = Join-Path $Root $ComposeFile
$SeedDir = Join-Path $Root "seed"
$SeedFile = Join-Path $SeedDir "n8n_data_clean.tar.gz"
$EnvFile = Join-Path $Root ".env"
$EnvExample = Join-Path $Root ".env.example"
$N8nVolume = "unibot-ueg_n8n_data"

Write-Host "============================================================" -ForegroundColor Cyan
Write-Host "  UniBOT (UEG) - Setup Pronto para Novos Desenvolvedores    " -ForegroundColor Cyan
Write-Host "============================================================" -ForegroundColor Cyan

# 1. Verificar Docker
Write-Host "`n[1/4] Verificando Docker..." -ForegroundColor Yellow
docker info | Out-Null
if ($LASTEXITCODE -ne 0) {
    throw "Docker nao esta rodando. Abra o Docker Desktop e tente novamente."
}

# 2. Preparar .env
if (-not (Test-Path $EnvFile) -and (Test-Path $EnvExample)) {
    Copy-Item $EnvExample $EnvFile
    Write-Host "  -> Arquivo .env criado a partir de .env.example" -ForegroundColor Gray
}

# 3. Semear volume limpo do n8n (com Data Table pronta, workflows vinculados e n8n-nodes-waha)
Write-Host "[2/4] Verificando volume unibot-ueg_n8n_data..." -ForegroundColor Yellow
$volExists = (docker volume ls --format "{{.Name}}" | Where-Object { $_ -eq $N8nVolume })
$shouldSeed = $ResetarBase -or (-not $volExists)

if ($shouldSeed) {
    if (-not (Test-Path $SeedFile)) {
        throw "Arquivo $SeedFile nao encontrado."
    }
    Write-Host "[3/4] Carregando instancia limpa pre-configurada (Base UEG 1.690 trechos + Drive Sync + n8n-nodes-waha)..." -ForegroundColor Yellow
    docker compose -f $ComposePath stop n8n 2>$null | Out-Null
    docker pull redis:latest | Out-Null
    docker volume create $N8nVolume | Out-Null
    docker run --rm `
        -v "${N8nVolume}:/target" `
        -v "${SeedDir}:/seed:ro" `
        redis:latest sh -c "find /target -mindepth 1 -delete && tar -xzf /seed/n8n_data_clean.tar.gz -C /target && chown -R 1000:1000 /target"
    if ($LASTEXITCODE -ne 0) { throw "Falha ao restaurar seed\n8n_data_clean.tar.gz." }
} else {
    Write-Host "[3/4] Volume $N8nVolume ja existe (preservando seus dados locais). Use -ResetarBase para resetar." -ForegroundColor Gray
}

# 4. Subir containers (WAHA sempre inicia limpo, sem sessao WhatsApp previa)
Write-Host "[4/4] Subindo containers Docker (redis, waha, n8n)..." -ForegroundColor Yellow
docker compose -f $ComposePath up -d
if ($LASTEXITCODE -ne 0) { throw "Falha ao subir containers Docker." }

Write-Host "`n============================================================" -ForegroundColor Green
Write-Host "  UniBOT pronto! Base UEG + Sync Drive ja estao configurados" -ForegroundColor Green
Write-Host "============================================================" -ForegroundColor Green
Write-Host "  n8n:            http://localhost:5678"
Write-Host "  WAHA Dashboard: http://localhost:3000/dashboard"
Write-Host "  Redis:          localhost:6379 (senha: default)"
Write-Host ""
Write-Host "O que falta fazer (apenas seus acessos pessoais):" -ForegroundColor Cyan
Write-Host "  1. Abra http://localhost:5678 e crie SUA conta local (Owner)."
Write-Host "     -> A Data Table 'Base Conhecimento UEG' (1.690 trechos), 'Sincronizar Base UEG'"
Write-Host "        (Drive 6h), 'Consultar Base UEG', 'n8n-nodes-waha', Redis e WAHA ja estao prontos!"
Write-Host "  2. No workflow 'WhatsApp', adicione SUA chave de API de IA (Gemini, Groq ou Ollama)."
Write-Host "  3. Em http://localhost:3000/dashboard, conecte SEU numero de testes via QR Code"
Write-Host "     e ative o workflow 'WhatsApp'."
Write-Host ""
Write-Host "Para versionar alteracoes no Git sem segredos: .\scripts\exportar_workflows.ps1" -ForegroundColor Gray

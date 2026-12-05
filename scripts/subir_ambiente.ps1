<#
.SYNOPSIS
    Inicializa o ambiente limpo de desenvolvimento do UniBOT (UEG) no Windows.
.DESCRIPTION
    1. Cria .env a partir de .env.example (se ainda nao existir).
    2. Sobe Redis, WAHA (sem sessao previa) e n8n (limpo, sem chaves de API) via Docker Compose.
    3. Instala automaticamente o community node n8n-nodes-waha dentro do container n8n.
    4. Importa as credenciais locais (Redis + WAHA) e os 3 workflows versionados.
.PARAMETER ComposeFile
    Arquivo docker-compose a usar (padrao: docker-compose.yml).
#>

param(
    [string]$ComposeFile = "docker-compose.yml"
)

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$ComposePath = Join-Path $Root $ComposeFile
$EnvFile = Join-Path $Root ".env"
$EnvExample = Join-Path $Root ".env.example"

Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host "  UniBOT (UEG) - Setup de Ambiente para Desenvolvedores   " -ForegroundColor Cyan
Write-Host "==========================================================" -ForegroundColor Cyan

# 1. Verificar Docker
Write-Host "`n[1/5] Verificando Docker..." -ForegroundColor Yellow
docker info | Out-Null
if ($LASTEXITCODE -ne 0) {
    throw "Docker nao esta rodando. Abra o Docker Desktop e tente novamente."
}

# 2. Preparar .env
if (-not (Test-Path $EnvFile) -and (Test-Path $EnvExample)) {
    Copy-Item $EnvExample $EnvFile
    Write-Host "  -> Arquivo .env criado a partir de .env.example" -ForegroundColor Gray
}

# 3. Subir containers limpos (redis, waha, n8n)
Write-Host "[2/5] Subindo containers Docker (redis, waha, n8n)..." -ForegroundColor Yellow
docker compose -f $ComposePath up -d
if ($LASTEXITCODE -ne 0) { throw "Falha ao subir containers Docker." }

# Aguardar n8n responder
Write-Host "[3/5] Aguardando n8n inicializar em http://localhost:5678..." -ForegroundColor Yellow
$ready = $false
for ($i = 0; $i -lt 45; $i++) {
    try {
        $resp = Invoke-WebRequest -Uri "http://localhost:5678/healthz" -UseBasicParsing -TimeoutSec 2
        if ($resp.StatusCode -eq 200) { $ready = $true; break }
    } catch {}
    Start-Sleep -Seconds 2
}
if (-not $ready) {
    Write-Warning "n8n demorou mais que o esperado; tentando continuar a configuracao..."
}

$n8nContainer = "unibot-ueg-n8n-1"

# 4. Instalar community node n8n-nodes-waha
Write-Host "[4/5] Verificando/instalando community node n8n-nodes-waha..." -ForegroundColor Yellow
$hasWahaNode = docker exec $n8nContainer sh -c "test -d /home/node/.n8n/nodes/node_modules/n8n-nodes-waha && echo YES || echo NO"
if ($hasWahaNode.Trim() -ne "YES") {
    docker exec $n8nContainer sh -c "mkdir -p /home/node/.n8n/nodes && cd /home/node/.n8n/nodes && npm init -y >/dev/null 2>&1 || true && npm install n8n-nodes-waha"
    if ($LASTEXITCODE -ne 0) { throw "Falha ao instalar n8n-nodes-waha." }
    Write-Host "  -> Reiniciando n8n para carregar o node WAHA..." -ForegroundColor Gray
    docker compose -f $ComposePath restart n8n | Out-Null
    Start-Sleep -Seconds 6
} else {
    Write-Host "  -> n8n-nodes-waha ja instalado." -ForegroundColor Gray
}

# 5. Importar credenciais locais (Redis + WAHA) e workflows versionados
Write-Host "[5/5] Importando credenciais locais (sem chaves LLM) e workflows versionados..." -ForegroundColor Yellow
docker exec $n8nContainer sh -c "rm -rf /tmp/unibot_seed && mkdir -p /tmp/unibot_seed/workflows"
docker cp (Join-Path $Root "config\credentials_template.json") "${n8nContainer}:/tmp/unibot_seed/credentials_template.json"
docker cp (Join-Path $Root "workflows\.") "${n8nContainer}:/tmp/unibot_seed/workflows/"

docker exec $n8nContainer n8n import:credentials --input=/tmp/unibot_seed/credentials_template.json | Out-Null
docker exec $n8nContainer n8n import:workflow --separate --input=/tmp/unibot_seed/workflows | Out-Null
docker exec $n8nContainer sh -c "rm -rf /tmp/unibot_seed"

Write-Host "`n==========================================================" -ForegroundColor Green
Write-Host "  Ambiente UniBOT pronto para desenvolvimento!" -ForegroundColor Green
Write-Host "==========================================================" -ForegroundColor Green
Write-Host "  n8n:            http://localhost:5678"
Write-Host "  WAHA Dashboard: http://localhost:3000/dashboard"
Write-Host "  Redis:          localhost:6379 (senha: default)"
Write-Host ""
Write-Host "Proximos passos manuais (apenas na 1a vez):" -ForegroundColor Cyan
Write-Host "  1. Acesse http://localhost:5678 e crie sua conta local no n8n."
Write-Host "  2. Em Data Tables, crie 'Base Conhecimento UEG' importando data\base_conhecimento_ueg.csv"
Write-Host "     (ou aponte o workflow 'Sincronizar Base UEG' e clique em Executar)."
Write-Host "  3. No workflow 'WhatsApp', adicione SUA chave de API de IA (Gemini, Groq ou Ollama)."
Write-Host "  4. Em http://localhost:3000/dashboard, conecte seu numero de testes via QR Code."
Write-Host "  5. Para salvar alteracoes no Git: .\scripts\exportar_workflows.ps1"

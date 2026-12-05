<#
.SYNOPSIS
    Exporta os workflows do container n8n local e sanitiza automaticamente para git commit.
.DESCRIPTION
    Remove emails pessoais, dados de owner/projeto, metadados volateis e IDs de credenciais
    de IA (Gemini/Groq/OpenAI) antes de gravar em workflows/.
#>

param(
    [string]$Container = "unibot-ueg-n8n-1"
)

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$TmpDir = Join-Path $Root ".tmp_wf_export"
$DstDir = Join-Path $Root "workflows"
$Sanitizer = Join-Path $Root "scripts\sanitizar_workflows.py"

if (Test-Path $TmpDir) { Remove-Item -Recurse -Force $TmpDir }

Write-Host "[1/3] Exportando workflows de $Container..." -ForegroundColor Yellow
docker exec $Container sh -c "rm -rf /tmp/unibot_export && mkdir -p /tmp/unibot_export"
docker exec $Container n8n export:workflow --all --separate --output=/tmp/unibot_export | Out-Null
docker cp "${Container}:/tmp/unibot_export" $TmpDir
docker exec $Container sh -c "rm -rf /tmp/unibot_export"

Write-Host "[2/3] Sanitizando JSONs (removendo emails, metadados volateis e credenciais LLM)..." -ForegroundColor Yellow
$pyCmd = if (Get-Command py -ErrorAction SilentlyContinue) { "py" } else { "python" }
& $pyCmd $Sanitizer $TmpDir $DstDir
if ($LASTEXITCODE -ne 0) { throw "Falha na sanitizacao dos workflows." }

Remove-Item -Recurse -Force $TmpDir

Write-Host "[3/3] Concluido! Revise as mudancas antes do commit:" -ForegroundColor Green
Write-Host "      git status"
Write-Host "      git diff workflows/"

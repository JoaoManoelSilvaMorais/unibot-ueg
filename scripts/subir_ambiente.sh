#!/usr/bin/env bash
set -euo pipefail

# Inicializa o ambiente pronto do UniBOT (UEG) em Linux/macOS — sem chaves de API nem login de WhatsApp.
# Uso:
#   ./scripts/subir_ambiente.sh                    (padrao: docker-compose.yml)
#   ./scripts/subir_ambiente.sh --linux            (docker-compose.linux.yml)
#   ./scripts/subir_ambiente.sh --arm              (docker-compose.arm.yml)
#   ./scripts/subir_ambiente.sh --resetar-base     (reseta o volume n8n_data para o seed limpo)

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
SEED_DIR="$ROOT/seed"
SEED_FILE="$SEED_DIR/n8n_data_clean.tar.gz"
COMPOSE_FILE="docker-compose.yml"
RESET_BASE=false
N8N_VOLUME="unibot-ueg_n8n_data"

for arg in "$@"; do
  case "$arg" in
    --linux) COMPOSE_FILE="docker-compose.linux.yml" ;;
    --arm) COMPOSE_FILE="docker-compose.arm.yml" ;;
    --resetar-base) RESET_BASE=true ;;
    *) echo "Opcao desconhecida: $arg"; exit 1 ;;
  esac
done

COMPOSE_PATH="$ROOT/$COMPOSE_FILE"

echo "============================================================"
echo "  UniBOT (UEG) - Setup Pronto para Novos Desenvolvedores    "
echo "============================================================"

echo "[1/4] Verificando Docker..."
docker info >/dev/null

if [ ! -f "$ROOT/.env" ] && [ -f "$ROOT/.env.example" ]; then
  cp "$ROOT/.env.example" "$ROOT/.env"
  echo "  -> .env criado a partir de .env.example"
fi

echo "[2/4] Verificando volume $N8N_VOLUME..."
VOL_EXISTS=false
if docker volume ls --format '{{.Name}}' | grep -qx "$N8N_VOLUME"; then
  VOL_EXISTS=true
fi

if [ "$RESET_BASE" = true ] || [ "$VOL_EXISTS" = false ]; then
  if [ ! -f "$SEED_FILE" ]; then
    echo "ERRO: $SEED_FILE nao encontrado."
    exit 1
  fi
  echo "[3/4] Carregando instancia limpa pre-configurada (Base UEG 1.690 trechos + Drive Sync + n8n-nodes-waha)..."
  docker compose -f "$COMPOSE_PATH" stop n8n >/dev/null 2>&1 || true
  docker pull redis:latest >/dev/null
  docker volume create "$N8N_VOLUME" >/dev/null
  docker run --rm \
    -v "$N8N_VOLUME:/target" \
    -v "$SEED_DIR:/seed:ro" \
    redis:latest sh -c "find /target -mindepth 1 -delete && tar -xzf /seed/n8n_data_clean.tar.gz -C /target && chown -R 1000:1000 /target"
else
  echo "[3/4] Volume $N8N_VOLUME ja existe (preservando dados locais). Use --resetar-base para resetar."
fi

echo "[4/4] Subindo containers Docker (redis, waha, n8n)..."
docker compose -f "$COMPOSE_PATH" up -d

echo ""
echo "UniBOT pronto! Data Table 'Base Conhecimento UEG' (1.690 trechos) e Sync Drive ja configurados."
echo "  n8n:            http://localhost:5678  (crie SUA conta local + coloque SUA chave de IA)"
echo "  WAHA Dashboard: http://localhost:3000/dashboard  (leia SEU QR Code de testes)"
echo "  Redis:          localhost:6379 (senha: default)"

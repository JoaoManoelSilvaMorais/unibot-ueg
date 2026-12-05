#!/usr/bin/env bash
set -euo pipefail

# Inicializa o ambiente limpo de desenvolvimento do UniBOT (UEG) em Linux/macOS.
# Uso:
#   ./scripts/subir_ambiente.sh           (padrao: docker-compose.yml)
#   ./scripts/subir_ambiente.sh --linux   (docker-compose.linux.yml)
#   ./scripts/subir_ambiente.sh --arm     (docker-compose.arm.yml)

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
COMPOSE_FILE="docker-compose.yml"

for arg in "$@"; do
  case "$arg" in
    --linux) COMPOSE_FILE="docker-compose.linux.yml" ;;
    --arm) COMPOSE_FILE="docker-compose.arm.yml" ;;
    *) echo "Opcao desconhecida: $arg"; exit 1 ;;
  esac
done

COMPOSE_PATH="$ROOT/$COMPOSE_FILE"
N8N_CONTAINER="unibot-ueg-n8n-1"

echo "=========================================================="
echo "  UniBOT (UEG) - Setup de Ambiente para Desenvolvedores   "
echo "=========================================================="

echo "[1/5] Verificando Docker..."
docker info >/dev/null

if [ ! -f "$ROOT/.env" ] && [ -f "$ROOT/.env.example" ]; then
  cp "$ROOT/.env.example" "$ROOT/.env"
  echo "  -> .env criado a partir de .env.example"
fi

echo "[2/5] Subindo containers Docker (redis, waha, n8n)..."
docker compose -f "$COMPOSE_PATH" up -d

echo "[3/5] Aguardando n8n inicializar em http://localhost:5678..."
for _ in $(seq 1 45); do
  if curl -fsS "http://localhost:5678/healthz" >/dev/null 2>&1; then
    break
  fi
  sleep 2
done

echo "[4/5] Verificando/instalando community node n8n-nodes-waha..."
if ! docker exec "$N8N_CONTAINER" test -d /home/node/.n8n/nodes/node_modules/n8n-nodes-waha; then
  docker exec "$N8N_CONTAINER" sh -c "mkdir -p /home/node/.n8n/nodes && cd /home/node/.n8n/nodes && (npm init -y >/dev/null 2>&1 || true) && npm install n8n-nodes-waha"
  echo "  -> Reiniciando n8n para carregar o node WAHA..."
  docker compose -f "$COMPOSE_PATH" restart n8n >/dev/null
  sleep 6
fi

echo "[5/5] Importando credenciais locais (sem chaves LLM) e workflows versionados..."
docker exec "$N8N_CONTAINER" sh -c "rm -rf /tmp/unibot_seed && mkdir -p /tmp/unibot_seed/workflows"
docker cp "$ROOT/config/credentials_template.json" "$N8N_CONTAINER:/tmp/unibot_seed/credentials_template.json"
docker cp "$ROOT/workflows/." "$N8N_CONTAINER:/tmp/unibot_seed/workflows/"

docker exec "$N8N_CONTAINER" n8n import:credentials --input=/tmp/unibot_seed/credentials_template.json >/dev/null
docker exec "$N8N_CONTAINER" n8n import:workflow --separate --input=/tmp/unibot_seed/workflows >/dev/null
docker exec "$N8N_CONTAINER" sh -c "rm -rf /tmp/unibot_seed"

echo ""
echo "Ambiente UniBOT pronto!"
echo "  n8n:            http://localhost:5678"
echo "  WAHA Dashboard: http://localhost:3000/dashboard"
echo "  Redis:          localhost:6379 (senha: default)"
echo "Consulte o README.md para conectar sua chave de IA e seu QR Code de testes."

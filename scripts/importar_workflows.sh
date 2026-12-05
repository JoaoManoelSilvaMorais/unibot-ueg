#!/usr/bin/env bash
set -euo pipefail

# Importa workflows versionados (apos git pull) para o container n8n local.
CONTAINER="${1:-unibot-ueg-n8n-1}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

echo "Importando workflows de workflows/ para $CONTAINER..."
docker exec "$CONTAINER" sh -c "rm -rf /tmp/unibot_import && mkdir -p /tmp/unibot_import"
docker cp "$ROOT/workflows/." "$CONTAINER:/tmp/unibot_import/"
docker exec "$CONTAINER" n8n import:workflow --separate --input=/tmp/unibot_import
docker exec "$CONTAINER" sh -c "rm -rf /tmp/unibot_import"

echo "Workflows atualizados! Recarregue http://localhost:5678 e confira sua credencial de IA."

#!/usr/bin/env bash
set -euo pipefail

# Exporta workflows do n8n local e sanitiza automaticamente para commit seguro no Git.
CONTAINER="${1:-unibot-ueg-n8n-1}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
TMP_DIR="$ROOT/.tmp_wf_export"

rm -rf "$TMP_DIR"
echo "[1/3] Exportando workflows de $CONTAINER..."
docker exec "$CONTAINER" sh -c "rm -rf /tmp/unibot_export && mkdir -p /tmp/unibot_export"
docker exec "$CONTAINER" n8n export:workflow --all --separate --output=/tmp/unibot_export >/dev/null
docker cp "$CONTAINER:/tmp/unibot_export" "$TMP_DIR"
docker exec "$CONTAINER" sh -c "rm -rf /tmp/unibot_export"

echo "[2/3] Sanitizando JSONs..."
python3 "$ROOT/scripts/sanitizar_workflows.py" "$TMP_DIR" "$ROOT/workflows"
rm -rf "$TMP_DIR"

echo "[3/3] Pronto! Rode 'git diff workflows/' para revisar antes do commit."

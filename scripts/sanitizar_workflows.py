#!/usr/bin/env python3
"""
Sanitiza workflows exportados do n8n para versionamento seguro no Git.
- Remove metadados pessoais (owner, email, creatorId, shared, pinData, staticData).
- Remove campos volateis de execucao/versao para manter git diff limpo.
- Remove vinculos de credenciais externas/LLM (Gemini, Groq, OpenAI, etc.),
  mantendo apenas as credenciais locais do Docker (Redis e WAHA sem chave).
- Garante WhatsApp com active=False por seguranca ao importar.
"""

from pathlib import Path
import json
import sys

ALLOWED_LOCAL_CRED_TYPES = {"redis", "wahaApi"}
VOLATILE_TOP_KEYS = {
    "shared",
    "updatedAt",
    "createdAt",
    "versionId",
    "activeVersionId",
    "versionCounter",
    "triggerCount",
    "staticData",
    "pinData",
    "versionMetadata",
}
WF_NAME_MAP = {
    "yd9UgvcHfddlmrzi": "WhatsApp.json",
    "S7PXOcjfmBiSZrB5": "Consultar_Base_UEG.json",
    "rZc7E9ji0rgqkrvQ": "Sincronizar_Base_UEG.json",
}


def sanitize_workflow(data: dict) -> dict:
    clean = {k: v for k, v in data.items() if k not in VOLATILE_TOP_KEYS}

    # WhatsApp inicia desativado ate o proximo dev configurar sua LLM e WhatsApp
    if clean.get("name") == "WhatsApp" or clean.get("id") == "yd9UgvcHfddlmrzi":
        clean["active"] = False

    # Limpar credenciais externas (LLM/APIs) nos nos, preservando apenas Redis/WAHA locais
    nodes = clean.get("nodes", [])
    for node in nodes:
        creds = node.get("credentials")
        if isinstance(creds, dict):
            filtered = {
                ctype: cval
                for ctype, cval in creds.items()
                if ctype in ALLOWED_LOCAL_CRED_TYPES
            }
            if filtered:
                node["credentials"] = filtered
            else:
                node.pop("credentials", None)

    return clean


def process_directory(src_dir: Path, dst_dir: Path) -> int:
    dst_dir.mkdir(parents=True, exist_ok=True)
    count = 0
    for jf in sorted(src_dir.glob("*.json")):
        raw = json.loads(jf.read_text(encoding="utf-8"))
        cleaned = sanitize_workflow(raw)
        wf_id = cleaned.get("id", "")
        target_name = WF_NAME_MAP.get(wf_id)
        if not target_name:
            safe = "".join(c if c.isalnum() or c in "_-" else "_" for c in cleaned.get("name", jf.stem))
            target_name = f"{safe}.json"
        out_path = dst_dir / target_name
        out_path.write_text(json.dumps(cleaned, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        print(f"  [OK] {target_name} (id={wf_id}, active={cleaned.get('active')})")
        count += 1
    return count


def main():
    if len(sys.argv) < 3:
        print("Uso: python sanitizar_workflows.py <pasta_origem_json> <pasta_destino_workflows>")
        sys.exit(1)
    src = Path(sys.argv[1])
    dst = Path(sys.argv[2])
    n = process_directory(src, dst)
    print(f"Total sanitizado: {n} workflow(s).")


if __name__ == "__main__":
    main()

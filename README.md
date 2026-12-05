# UniBOT — Assistente Virtual Institucional da UEG (`v1.0.0`)

Repositório versionado oficial do projeto **UniBOT (Universidade Estadual de Goiás)** para continuidade por novos desenvolvedores.  
**100% livre de segredos pessoais:** nenhuma chave de API (Gemini/Groq/OpenAI), nenhum token MCP, nenhuma conta pessoal do n8n e nenhuma sessão de WhatsApp estão incluídos neste repositório.

---

## Arquitetura do Projeto

```text
WhatsApp (Teste)
   │
   ▼
WAHA (:3000 • GOWS CORE • webhook global)
   │  POST http://host.docker.internal:5678/webhook/webhook
   ▼
n8n (:5678 • SQLite + community node n8n-nodes-waha)
   ├── Workflow 1: WhatsApp (Switch privado → Prompt vivo Drive → AI Agent v3.1 → WAHA)
   ├── Workflow 2: Consultar Base UEG (Tool local pontuada PT-BR na Data Table)
   ├── Workflow 3: Sincronizar Base UEG (A cada 6h via embeddedfolderview → 195 .md → 1.690 chunks)
   ├── Redis (:6379 • Memória conversacional isolada por chatId, TTL 3600s)
   └── LLM Chat Model (intercambiável: Gemini, Groq, Ollama, OpenAI...)
```

---

## Estrutura do Repositório

| Pasta / Arquivo | Função |
| --- | --- |
| `docker-compose.yml` | Stack local padrão (Windows/macOS) — `redis`, `waha`, `n8n` (e `postgres` com PGVector opcional sob `--profile pgvector`) |
| `docker-compose.linux.yml` / `.arm.yml` | Variantes prontas para Linux AMD64 e Apple Silicon / ARM64 |
| `seed/n8n_data_clean.tar.gz` | Instância limpa pré-configurada do n8n (`2,27 MB`): **Data Table `Base Conhecimento UEG` já populada (1.690 trechos)**, 3 workflows vinculados, `n8n-nodes-waha` instalado e Redis/WAHA prontos — **ZERO chaves de API, ZERO login pessoal e ZERO WhatsApp** |
| `workflows/` | Os 3 workflows n8n **sanitizados e prontos para `git diff`** |
| `config/credentials_template.json` | Apenas credenciais locais Docker (**Redis** e **WAHA sem chave**) — sem nenhuma API Key de IA |
| `config/mcp_config.example.json` | Modelo para integrar o Antigravity ao `n8n-mcp` localmente |
| `data/base_conhecimento_ueg.csv` | Snapshot pronto com **1.690 trechos** dos 195 documentos `.md` públicos da UEG |
| `scripts/` | Automação de setup (`subir_ambiente`), exportação sanitizada (`exportar_workflows`) e importação (`importar_workflows`) |
| `tools/pdf-para-markdown/` | Pipeline oficial para converter novos **PDFs (incluindo escaneados com OCR automático `pt-BR`)** em `.md` prontos para o Google Drive |
| `docs/` | Documentação técnica, instruções oficiais, critérios de qualidade, 12 casos de teste (`CT01–CT12`), plano 2026 e relatório forense `429 TPM` |
| `apresentacao/` | Apresentação HTML/CSS interativa + `.pptx` (`dom-to-pptx`) + logo oficial SVG |

---

## Subindo o Ambiente do Zero (Desenvolvedor Novo)

### Pré-requisitos
- **Docker Desktop** (Windows/macOS) ou **Docker Engine + Compose v2** (Linux)
- **Git** e **Python 3.10+** (usado pelo sanitizador ao versionar workflows)

### 1. Inicializar stack já com a Base UEG + Sync Drive prontos (1 comando)
- **Windows (PowerShell):**
  ```powershell
  powershell -ExecutionPolicy Bypass -File .\scripts\subir_ambiente.ps1
  ```
- **Linux (AMD64):**
  ```bash
  chmod +x scripts/*.sh
  ./scripts/subir_ambiente.sh --linux
  ```
- **macOS Apple Silicon (ARM64):**
  ```bash
  chmod +x scripts/*.sh
  ./scripts/subir_ambiente.sh --arm
  ```
*(Dica: passe `-ResetarBase` no Windows ou `--resetar-base` no Linux/Mac se quiser zerar o volume do n8n de volta para o estado inicial limpo.)*

### 2. O que o novo desenvolvedor precisa configurar (apenas seus acessos pessoais!)
Você **não** precisa criar a Data Table, nem importar CSV, nem instalar `n8n-nodes-waha`, nem configurar Redis/WAHA ou vincular workflows — tudo isso já vem pronto! Faça apenas:

1. **Criar sua conta local no n8n:** acesse `http://localhost:5678` e preencha a tela inicial de cadastro do dono (*Set up owner account*). Assim que entrar, você já verá:
   - Data Table **`Base Conhecimento UEG`** com **1.690 trechos** dos 195 `.md` da UEG prontos.
   - **`Sincronizar Base UEG`** publicado (atualiza automaticamente do Google Drive a cada 6h ou clicando em *Execute*).
   - **`Consultar Base UEG`** publicado e já vinculado ao **`WhatsApp`**.
2. **Adicionar SUA chave de IA (LLM):**
   - Abra o workflow **`WhatsApp`**, clique no nó do modelo de linguagem (**Google Gemini Chat Model**, ou troque por **Groq** / **Ollama**) e cadastre **sua própria API Key**.
3. **Conectar SEU WhatsApp de testes no WAHA:**
   - Acesse `http://localhost:3000/dashboard`, clique em **Add Worker** (`http://localhost:3000`, sem API Key), inicie a sessão `default` e leia o QR Code com um número de testes.
   - *(Não adicione webhook na sessão — `WHATSAPP_HOOK_URL` já está configurado globalmente no `docker-compose.yml` para evitar duplicidade!)*
4. **Ativar o bot:** no n8n, clique em **Publish / Active** no workflow **`WhatsApp`**.

---

## Fluxo de Versionamento no Git (Para a Equipe)

Sempre que alterar um workflow na interface do n8n:
```powershell
# 1. Exportar e sanitizar automaticamente (remove emails e IDs de chaves LLM)
.\scripts\exportar_workflows.ps1

# 2. Conferir o diff limpo
git diff workflows/

# 3. Commitar e abrir PR
git add workflows/
git commit -m "feat(busca): reduz retorno para 3 trechos limpos"
```

Quando puxar alterações de outros desenvolvedores:
```powershell
git pull
.\scripts\importar_workflows.ps1
```
Consulte [CONTRIBUTING.md](CONTRIBUTING.md) para detalhes completos do fluxo de trabalho.

---

## Próximos Passos Prioritários (Backlog `v1.1+`)

1. **P0 — Otimização de Tokens (`Consultar Base UEG` + `Redis`):**
   - Reduzir retorno de 5 para **3 trechos** (teto ~3.500–4.000 chars) e remover separadores `| --- |` de tabelas Markdown (ver `docs/RELATORIO_CAUSA_RATE_LIMIT.md`).
   - Reduzir `contextWindowLength` no `Redis Chat Memory` de `10` para `4–6`.
   - Padronizar citação explícita da fonte documental na resposta ao usuário (`Plano ID 16`).
2. **P1 — Homologação & Evolução RAG:**
   - Executar formalmente os **12 Casos de Teste** (`docs/Casos_de_Teste.md`: `CT01–CT12`) e auditoria LGPD/Segurança (`Plano IDs 19–21`).
   - Evoluir busca lexical para **RAG semântico/híbrido** ativando o container PGVector já previsto (`docker compose --profile pgvector up -d`).
   - Implementar **debounce no Redis** para agrupar mensagens picadas no WhatsApp.
3. **P2 — Piloto & Produção UEG:**
   - Conduzir piloto controlado com comunidade acadêmica (`Plano IDs 23–26`).
   - Deploy em VPS/servidor UEG com HTTPS/Nginx, reativando `WAHA_API_KEY` + senha no Dashboard e criando `Error Trigger` de alertas.

---

## Pausar Ambiente Local Sem Perder Dados
```powershell
docker compose stop   # pausa preservando volumes
docker compose start  # retoma exatamente onde parou
```
*(Atenção: `docker compose down -v` apaga os volumes locais!)*

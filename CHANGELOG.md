# Changelog — UniBOT (UEG)

Todas as alterações relevantes do projeto UniBOT são documentadas neste arquivo seguindo [Keep a Changelog](https://keepachangelog.com/pt-BR/1.1.0/) e [Versionamento Semântico](https://semver.org/lang/pt-BR/).

## [Unreleased] — Backlog para Próximos Desenvolvedores

### Planejado (P0 — Desbloqueio & Qualidade)
- Otimizar `Consultar Base UEG` para retornar no máximo 3 trechos (~3.500–4.000 caracteres) com limpeza de ruído de tabelas Markdown (`| --- |`).
- Reduzir janela do `Redis Chat Memory` de 10 para 4–6 mensagens.
- Definir provedor/plano LLM com cota TPM adequada para atendimento simultâneo.
- Padronizar citação explícita da fonte documental nas respostas ao usuário final (Plano 2026 — ID 16).

### Planejado (P1 — Homologação & Arquitetura RAG)
- Executar bateria formal dos 12 casos de teste (`CT01–CT12`) e auditoria de segurança/LGPD (Plano 2026 — IDs 19–21).
- Evoluir busca lexical para busca semântica/híbrida usando embeddings + `PGVector` (`docker compose --profile pgvector up -d`).
- Implementar debounce de mensagens no Redis para agrupar mensagens fragmentadas no WhatsApp.

### Planejado (P2 — Piloto & Produção)
- Executar piloto controlado com estudantes e servidores da UEG (Plano 2026 — Fase 6).
- Hardening de produção: VPS com HTTPS/Nginx, ativação de `WAHA_API_KEY` e senha de dashboard (`sha512`), e workflow `Error Trigger` de monitoramento.
- Concluir Seminários 3, 4 e 5 e consolidar documentação final (Plano 2026 — Fase 7).

---

## [1.0.0] — 2026-12-05

### Adicionado
- **Infraestrutura Docker Compose (`docker-compose.yml`, `.linux.yml`, `.arm.yml`):**
  - Stack completa com `n8n`, `WAHA` (engine `GOWS CORE` com correção de autenticação local `v2026.10.1`), `Redis` e perfil opcional `pgvector` (`pgvector/pgvector:pg16`).
- **Workflow 1 — `WhatsApp` (`workflows/WhatsApp.json`):**
  - Recepção via Webhook global do WAHA, normalização de payload, `Switch` estrito para chats privados (bloqueia `@g.us`, `@broadcast`, `@newsletter` e `fromMe`), leitura ao vivo de `UniBOT_Instrucoes_Melhoradas.md` no Google Drive, `AI Agent v3.1` (`enableStreaming: false`, timeout `180s`), memória `Redis` por `chatId` (TTL `3600s`) e retorno com `Send Seen` + `Send Text`.
- **Workflow 2 — `Consultar Base UEG` (`workflows/Consultar_Base_UEG.json`):**
  - Sub-workflow ferramenta (`consultar_base_ueg`) com normalização de acentos, remoção de stopwords PT-BR e ranqueamento local (`+15/+12/+6/+2`) retornando os trechos mais relevantes com nome do documento de origem (`~1,28s`, zero tokens na filtragem).
- **Workflow 3 — `Sincronizar Base UEG` (`workflows/Sincronizar_Base_UEG.json`):**
  - Atualização automática a cada 6 horas (e gatilho manual) via `embeddedfolderview` do Google Drive (superando o teto de 50 arquivos para capturar todos os **195 arquivos `.md`** sem OAuth), download em lotes de 10 (`200ms`), chunking (`3.000` chars / `300` overlap) e troca atômica na Data Table (**1.690 trechos**).
- **Instância Pré-Configurada Limpa (`seed/n8n_data_clean.tar.gz`):**
  - Volume seed sanitizado e validado em container isolado contendo a Data Table `Base Conhecimento UEG` já criada e populada com **1.690 trechos**, workflows `Sincronizar Base UEG` e `Consultar Base UEG` publicados e vinculados, `n8n-nodes-waha` pré-instalado e credenciais locais Redis/WAHA sob nova chave de encriptação — **zero chaves de API, zero histórico pessoal e zero sessão WhatsApp**.
- **Conversor Oficial de PDFs com OCR (`tools/pdf-para-markdown/`):**
  - Pipeline unificado ([converter_pdfs_ocr.py](tools/pdf-para-markdown/converter_pdfs_ocr.py) + [ocr_windows.ps1](tools/pdf-para-markdown/ocr_windows.ps1)) baseado em `MarkItDown` + `PyMuPDF` + motor OCR nativo do Windows (`Windows.Media.Ocr.OcrEngine`, `pt-BR`, com fallback automático para `Tesseract` no Linux/macOS) para transformar novos PDFs nativos, híbridos ou 100% escaneados em `.md` prontos para o Google Drive.
- **Automação de Versionamento & Onboarding (`scripts/`):**
  - Scripts `subir_ambiente`, `exportar_workflows`, `importar_workflows` e `sanitizar_workflows.py` para manter o Git 100% livre de segredos pessoais.
- **Documentação Técnica, QA e Apresentação (`docs/` e `apresentacao/`):**
  - Instruções oficiais, Critérios de Qualidade (6 pilares + 5 respostas literais), Caderno de Testes (`CT01–CT12`), Plano de Atividades 2026, Relatório Forense `429 Rate Limit`, Guia Didático da Consulta `.md` e Apresentação HTML/CSS + `.pptx`.

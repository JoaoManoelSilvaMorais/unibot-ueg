# Guia de Contribuição & Versionamento — UniBOT (UEG)

Este guia garante que todos os próximos desenvolvedores consigam evoluir o UniBOT de forma colaborativa, rastreável e **sem jamais vazar chaves de API, dados de alunos ou sessões de WhatsApp**.

---

## 1. Regras de Ouro de Segurança (Obrigatório)

1. **NUNCA commite:**
   - Arquivos `.env`, `*.sqlite`, `volumes/`, `*.tar.gz`, `*.zip` ou sessões do WAHA.
   - Chaves de API (Gemini `AIza...`, Groq `gsk_...`, OpenAI `sk-...`, tokens Bearer MCP).
   - E-mails pessoais, números de telefone ou prints de conversas reais do WhatsApp.
2. **SEMPRE use `scripts/exportar_workflows.ps1` (ou `.sh`)** antes de commitar alterações do n8n — o script executa `scripts/sanitizar_workflows.py`, removendo automaticamente o bloco `shared` (e-mail do dono local), campos voláteis e vínculos de credenciais de IA.
3. **Mantenha o workflow `WhatsApp` com `active: false` no JSON versionado** para evitar disparos automáticos acidentais quando outro dev importar o fluxo.

---

## 2. Fluxo de Desenvolvimento (GitOps com n8n)

1. Crie uma branch a partir de `main`:
   ```bash
   git checkout -b feat/otimizar-chunks-consulta
   ```
2. Suba o ambiente local e faça suas alterações na interface do n8n (`http://localhost:5678`).
3. Exporte os workflows sanitizados:
   ```powershell
   .\scripts\exportar_workflows.ps1
   ```
4. Revise o `git diff workflows/` confirmando que:
   - Apenas a lógica desejada mudou.
   - Não há nenhum e-mail pessoal, chave de API ou credencial de IA no diff.
5. Teste os cenários impactados de `docs/Casos_de_Teste.md` (`CT01–CT12`).
6. Atualize a seção `[Unreleased]` do `CHANGELOG.md`, faça commit seguindo [Conventional Commits](https://www.conventionalcommits.org/pt-br/) (`feat:`, `fix:`, `docs:`, `chore:`) e abra o Pull Request.

---

## 3. Convenção de Versões (Tags Git)

Ao concluir um marco relevante (ex.: otimização de TPM + homologação `CT01–CT12` concluída):
1. Mova os itens de `[Unreleased]` para a nova versão em `CHANGELOG.md` (ex.: `[1.1.0]`).
2. Crie uma tag anotada na `main`:
   ```bash
   git tag -a v1.1.0 -m "Release v1.1.0 — Otimizacao TPM e homologacao CT01-CT12"
   git push origin main --tags
   ```

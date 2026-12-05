# Relatório de Causa Raiz — Erro `429 Rate Limit (TPM: Limit 8000)` no Groq

**Data:** 28/11/2026  
**Workflow analisado:** `WhatsApp` (`yd9UgvcHfddlmrzi`) e sub-workflow `Consultar Base UEG` (`S7PXOcjfmBiSZrB5`)  
**Modelo utilizado:** `openai/gpt-oss-20b` (Groq — tier gratuito `on_demand`)  
**Execuções analisadas:** `#44` (`WhatsApp`) e `#45` (`Consultar Base UEG`)

---

## 1. Resumo Executivo

O erro `Rate limit reached for model openai/gpt-oss-20b ... on tokens per minute (TPM): Limit 8000, Used 1933, Requested 7805` **não** é causado por haver muitos arquivos `.md` (195 arquivos) na pasta do Google Drive, nem por falta de "potência" ou inteligência da IA.

A causa real é a combinação de:
1. Um limite muito baixo de **Tokens Por Minuto (8.000 TPM)** no plano gratuito do modelo `openai/gpt-oss-20b` na Groq; e
2. Um consumo de **~10.000 tokens em menos de 2 segundos** para responder a uma única pergunta, porque o `AI Agent` faz **2 chamadas** ao modelo e o retorno da ferramenta `consultar_base_ueg` entregou **15.316 caracteres** (~5.500+ tokens) de uma só vez.

---

## 2. Evidências Reais da Execução (`#44` e `#45`)

Quando chegou a pergunta `"dias de matrícula UEG"` na execução `#44`:

1. **1ª chamada ao `Groq Chat Model` (`616 ms` — sucesso):**
   - Conteúdo enviado: *System Message* (`UniBOT`, ~8 KB) + histórico do `Redis Chat Memory` + pergunta do usuário + definição da ferramenta `consultar_base_ueg`.
   - Tokens consumidos: **`2.166` promptTokens + `57` completionTokens = `2.223` totalTokens**.
   - Na janela deslizante de 1 minuto da Groq, ficaram contabilizados **`Used: 1.933` tokens**.

2. **Execução da ferramenta `consultar_base_ueg` (execução `#45`, `1.289 ms` — sucesso):**
   - A ferramenta **não** leu nem enviou os 195 arquivos `.md` para a IA.
   - O sub-workflow `Consultar Base UEG` consultou a Data Table local (`Base Conhecimento UEG`, 1.690 trechos) e filtrou apenas os **5 melhores trechos** para a consulta `"dias de matrícula UEG"`.
   - Os 5 trechos retornados somaram **`15.316` caracteres** (`16.197` bytes no payload da tool), em grande parte compostos por tabelas Markdown extensas (ex.: `Calendário Acadêmico.md` com separadores `| --- | --- |` e espaços extras).

3. **2ª chamada ao `Groq Chat Model` (`75 ms` — erro `429`):**
   - Para gerar a resposta final, o `AI Agent` reenviou na mesma requisição:
     - `2.166` tokens (System Message + histórico + pergunta)
     - `+ ~5.639` tokens (resultado de `15.316` caracteres da ferramenta + metadados da chamada/resposta)
     - **Total solicitado (`Requested`):** **`7.805` tokens**.
   - Como já havia **`Used: 1.933`** na janela do minuto e o limite do plano é **`Limit: 8.000` TPM**:
     - `1.933 + 7.805 = 9.738 tokens` > `8.000 TPM` → requisição bloqueada pela Groq com `429 Too Many Requests`.

---

## 3. Isso acontece por ter muitos `.md` ou por precisar de uma IA mais potente?

- **Quantidade de arquivos `.md` (195 arquivos):** **Não é a causa.** Toda a busca e filtragem acontecem localmente no n8n (`Consultar Base UEG`), sem gastar tokens da IA. Mesmo que a pasta tivesse apenas **2 arquivos `.md`**, o mesmo erro ocorreria sempre que a ferramenta retornasse 5 trechos de 3.000 caracteres (~15.300 caracteres).
- **Necessidade de uma "IA mais potente":** **Não é falta de inteligência/capacidade do modelo.** Um modelo mais avançado com o mesmo teto de **8.000 TPM** falharia exatamente da mesma forma. O gargalo é exclusivamente **limite de vazão (TPM)** vs. **tamanho do contexto enviado em 2 chamadas**.

---

## 4. Recomendações de Correção

### A) Otimização imediata (gratuita, mantém funcionamento dentro de 8.000 TPM)
1. **Reduzir o tamanho do retorno em `Consultar Base UEG`:**
   - Limitar para no máximo **3 trechos** ou um teto total de **~3.500 a 4.000 caracteres** (em vez de 5 × 3.000 = ~15.300 caracteres).
   - Remover separadores repetitivos de tabela Markdown (`| --- |`) e espaços múltiplos antes de devolver o texto ao `AI Agent`.
   - Impacto estimado: reduz a 2ª chamada de **7.805 tokens** para **~3.000–3.500 tokens**, mantendo o turno completo (~5.200–5.700 tokens) abaixo de `8.000 TPM`.
2. **Enxugar o histórico na memória do Redis:**
   - Reduzir `contextWindowLength` no nó `Redis Chat Memory` de `10` para `4` ou `6` interações.

### B) Para escala (múltiplas pessoas conversando ao mesmo tempo)
- Mesmo após otimizar para ~5.000 tokens por pergunta, uma cota de **8.000 TPM** comporta apenas **~1 pergunta por minuto**.
- Para atendimento simultâneo em produção no WhatsApp, é necessário usar um modelo ou plano com **TPM maior** (por exemplo, *Dev Tier* na Groq ou plano pago/Pay-as-you-go no Gemini).

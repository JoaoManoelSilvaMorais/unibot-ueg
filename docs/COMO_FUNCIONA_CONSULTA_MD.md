# Como Funciona a Consulta dos Arquivos `.md` no UniBOT

Este documento explica, de forma simples e passo a passo, como o chatbot lê as instruções e consulta a pasta de arquivos `.md` do Google Drive sem acessar a internet aberta e sem precisar enviar todos os documentos de uma vez para a IA.

---

## Visão Geral: por que não ler tudo do Drive na hora?

No projeto existem **dois tipos de leitura** no Google Drive:

1. **Arquivo de Instrução Central (`UniBOT_Instrucoes...md`):** é um arquivo pequeno (~8 KB) com as regras de comportamento do bot. Ele é lido **ao vivo do Google Drive** toda vez que chega uma mensagem.
2. **Pasta da Base de Conhecimento (`195` arquivos `.md`):** somando todos os documentos (calendário, telefones, resoluções, editais, relatórios), são **milhares de páginas** (~5 MB só nos trechos indexados). Se o bot tentasse baixar os 195 arquivos e enviar tudo para a IA a cada mensagem no WhatsApp:
   - demoraria minutos para baixar;
   - estouraria o limite de tokens da IA na hora;
   - custaria muito caro ou seria bloqueado por limite de uso.

Para resolver isso, a pasta de `.md` funciona como uma **biblioteca indexada dentro do próprio n8n**, em **3 workflows** que trabalham juntos.

---

## Os 3 Workflows e seus Papéis

```text
[Google Drive: Pasta com 195 .md]
        │
        │  (1) Sincroniza a cada 6 horas ou manual
        ▼
[Workflow: Sincronizar Base UEG]
        │  baixa, fatia em 1.690 trechos e salva
        ▼
[Data Table: Base Conhecimento UEG]  ◄── (banco interno do n8n)
        ▲
        │  (2) Busca por palavras-chave sob demanda
[Sub-workflow: Consultar Base UEG]
        ▲
        │  (3) Chamado como ferramenta pelo AI Agent
[Workflow principal: WhatsApp]
```

---

## Etapa 1 — Como os `.md` chegam e ficam atualizados (`Sincronizar Base UEG`)

Em vez de baixar os 195 arquivos quando alguém manda "Oi" no WhatsApp, o workflow **`Sincronizar Base UEG`** (`rZc7E9ji0rgqkrvQ`) faz esse trabalho pesado em segundo plano:

1. **Quando roda:** automaticamente **a cada 6 horas** (nó `A Cada 6 Horas`) ou quando você clica em executar manualmente (`Executar Agora`).
2. **Listagem da pasta:** o nó `Listar Pasta Drive` acessa a visualização pública da pasta (`embeddedfolderview`), que retorna a lista completa dos **195 arquivos `.md`** sem precisar de login OAuth nem chave de API do Google.
3. **Extração e download:** o nó `Extrair Arquivos MD` pega o `file_id` e o `titulo` de cada `.md`, e o nó `Baixar Conteudo MD` baixa o texto de todos em pequenos lotes (10 por vez).
4. **Fatiamento (*Chunking*):** o nó `Dividir em Trechos` corta arquivos grandes em pedaços de até **3.000 caracteres** (com **300 caracteres de sobreposição** entre um pedaço e o seguinte, para nenhuma frase ou regra importante ficar cortada ao meio).
   - No total, os **195 arquivos** viram **1.690 trechos** (`file_id`, `titulo`, `chunk_index`, `conteudo`).
5. **Atualização segura:** só depois que tudo foi baixado e fatiado, o nó `Limpar Base Antiga` limpa os dados antigos e `Inserir Trechos` grava os novos trechos na Data Table **`Base Conhecimento UEG`** (`VQeSdyzILP7ALdyP`).

---

## Etapa 2 — O que acontece quando alguém manda mensagem (`WhatsApp`)

Quando um contato envia uma mensagem **privada** no WhatsApp (`yd9UgvcHfddlmrzi`):

1. **Filtro de segurança (`Dados` + `Switch`):** o fluxo extrai os campos da mensagem (`chatId`, `message`, `isGroup`, `fromMe`, etc.) e garante que o bot **só responda a mensagens privadas recebidas** — ignorando grupos (`@g.us`), status (`@broadcast`), canais (`@newsletter`) e mensagens enviadas pelo próprio bot.
2. **Leitura da Instrução Central (`Buscar Instrucao Central`):** baixa na hora o `.md` central do Google Drive e injeta no **System Message** do `AI Agent`.
   - Junto com essa instrução, o agente recebe a regra: *não tem acesso à internet e deve consultar a ferramenta `consultar_base_ueg` antes de responder qualquer dúvida factual sobre a UEG*.
3. **Decisão da IA:**
   - Se for apenas um cumprimento simples (ex.: `"Boa tarde"`), a IA responde direto sem gastar tempo consultando documentos.
   - Se for uma pergunta sobre a UEG (ex.: *"Qual o calendário acadêmico?"* ou *"Quais os dias de matrícula?"*), a IA aciona a ferramenta **`consultar_base_ueg`**, enviando palavras-chave no campo `consulta` (ex.: `"calendario academico"`).

---

## Etapa 3 — Como a busca encontra a resposta certa (`Consultar Base UEG`)

Quando o `AI Agent` chama `consultar_base_ueg`, entra em ação o sub-workflow **`Consultar Base UEG`** (`S7PXOcjfmBiSZrB5`):

1. **Carrega os trechos (`Ler Base Conhecimento`):** lê os trechos armazenados na Data Table `Base Conhecimento UEG`.
2. **Prepara a consulta (`Buscar Trechos Relevantes`):**
   - Remove acentos e coloca tudo em minúsculas (`"Matrícula"` vira `"matricula"`), para não errar por falta de acento ou letra maiúscula.
   - Remove palavras muito comuns que não ajudam a diferenciar assuntos (*stopwords*, como `de`, `da`, `como`, `qual`, `para`, `ueg`).
3. **Calcula uma pontuação (*score*) para cada um dos 1.690 trechos:**
   - **+15 pontos** se a frase inteira buscada aparecer no **título** do arquivo `.md`;
   - **+12 pontos** se a frase inteira aparecer no **conteúdo** do trecho;
   - **+6 pontos** para cada palavra-chave encontrada no **título**;
   - **+2 pontos** por ocorrência da palavra-chave no **conteúdo** (limitado a até 5 ocorrências por termo, para um arquivo repetitivo não dominar tudo).
4. **Seleciona os melhores trechos:** ordena pela maior pontuação e devolve apenas os **5 trechos mais bem pontuados**, identificados assim:
   ```text
   [Documento 1: Arthur R. Ramos - Calendário Acadêmico.md (trecho 1)]
   <conteúdo do trecho>
   ```
5. **Resposta no WhatsApp:** a IA lê **somente esses trechos retornados**, formula a resposta seguindo o padrão do UniBOT (ou avisa que não encontrou informação confiável, se nada retornar) e envia pelo WAHA (`WAHA - Visualizar` → `WAHA - Responder`).

---

## Resumo das Vantagens e Limitações desse Modelo

### Pontos fortes
- **Gratuito e local:** não precisa pagar banco vetorial externo nem gastar créditos de *embeddings* para indexar 195 arquivos.
- **Sempre sincronizado com o Drive:** novos arquivos `.md` colocados na pasta entram automaticamente na base no próximo ciclo de 6 horas (ou imediatamente ao rodar `Sincronizar Base UEG`).
- **Sem acesso à internet:** a IA responde apenas com base na instrução central e nos trechos retornados pela ferramenta.

### Limitações para conhecer
- **Busca por palavras exatas (não por sinônimos):** como a pontuação compara palavras-chave (e não significado semântico por *embeddings*), se um documento usar um termo muito diferente da pergunta, a IA precisa tentar buscar com outra palavra-chave na ferramenta.
- **Tamanho dos trechos vs. limite do modelo gratuito:** enviar 5 trechos de até 3.000 caracteres pode gerar ~15.000 caracteres de contexto na 2ª chamada ao modelo — o que pode estourar limites baixos de *Tokens Por Minuto (TPM)* em planos gratuitos (como os 8.000 TPM do `openai/gpt-oss-20b` na Groq), sendo recomendável reduzir o limite de trechos/caracteres retornados ou usar um plano/modelo com TPM maior.

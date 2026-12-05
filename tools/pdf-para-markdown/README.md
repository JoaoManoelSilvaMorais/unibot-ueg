# Conversor de PDFs (com OCR Automático) para Markdown — UniBOT (UEG)

Esta pasta reúne o pipeline oficial utilizado para converter os **195 PDFs da UEG** (incluindo documentos **totalmente escaneados** e **híbridos**) em arquivos `.md` prontos para a pasta `Base de Conhecimento (MarkDown)` no Google Drive.

## Como funciona

O script [converter_pdfs_ocr.py](converter_pdfs_ocr.py) executa automaticamente 4 etapas em um único comando:

1. **Extração principal (`MarkItDown`):** converte textos e tabelas nativas dos PDFs para Markdown.
2. **Detecção inteligente de páginas escaneadas (`PyMuPDF`):** identifica páginas sem camada de texto (`< 20` caracteres com imagem/desenho) ou páginas híbridas (`< 150` caracteres com imagem cobrindo ≥ 25% da página) e renderiza em PNG de alta legibilidade (`150–250 DPI`).
3. **OCR automático em português:**
   - **Windows 10/11 (padrão):** usa o motor nativo WinRT do próprio Windows ([ocr_windows.ps1](ocr_windows.ps1), `Windows.Media.Ocr.OcrEngine` em `pt-BR`) — **não precisa instalar Tesseract nem pagar API**.
   - **Linux / macOS:** detecta e usa automaticamente o `tesseract` (`-l por`) caso esteja instalado.
4. **Mesclagem limpa:** integra o texto OCR de volta nos `.md` correspondentes e entrega todos os arquivos `.md` prontos em uma única pasta (ex.: `./markdown`), pronta para subir no Google Drive e ser absorvida automaticamente pelo workflow `Sincronizar Base UEG`.

---

## Instalação (apenas 1 vez)

Requer **Python 3.10 a 3.14** (no Windows, verifique com `py --list`):

```powershell
cd tools\pdf-para-markdown
pip install -r requirements.txt
```

> **Linux / macOS (OCR):** para OCR em PDFs escaneados fora do Windows, instale também o Tesseract em português:
> - Ubuntu/Debian: `sudo apt install tesseract-ocr tesseract-ocr-por`
> - macOS: `brew install tesseract tesseract-lang`

---

## Como usar

### Converter uma pasta inteira de PDFs (modo lote)
```powershell
python converter_pdfs_ocr.py "C:\caminho\para\meus_pdfs" -o "C:\caminho\para\markdown"
```

### Incluir subpastas (`--recursivo`)
```powershell
python converter_pdfs_ocr.py "C:\caminho\para\meus_pdfs" -o "C:\caminho\para\markdown" --recursivo
```

### Converter um único PDF escaneado
```powershell
python converter_pdfs_ocr.py "edital_escaneado.pdf" -o ".\markdown"
```

### Opções úteis
| Flag | Descrição |
| --- | --- |
| `-o, --saida` | Pasta onde os `.md` serão gravados (padrão: `<entrada>/markdown`) |
| `--recursivo` | Percorre subpastas dentro da pasta de entrada |
| `--ocr auto\|windows\|tesseract\|none` | Seleciona o motor de OCR (padrão: `auto`) |
| `--dpi 250` | Resolução de renderização das páginas escaneadas (padrão: `250`) |
| `--extrair-imagens` | Cria uma subpasta por documento com as imagens extraídas em `img/` |

---

## Fluxo completo até o UniBOT responder sobre um novo PDF
1. Converta os novos PDFs com `python converter_pdfs_ocr.py ./novos_pdfs -o ./markdown`.
2. Faça upload dos `.md` gerados para a pasta `Base de Conhecimento (MarkDown)` no Google Drive.
3. Aguarde o ciclo automático de 6h do workflow **`Sincronizar Base UEG`** no n8n — ou clique em **Execute** nele para atualizar imediatamente.

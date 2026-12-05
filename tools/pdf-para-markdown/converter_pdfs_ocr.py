#!/usr/bin/env python3
"""
Conversor de PDFs (nativos, híbridos e escaneados com OCR) para Markdown (.md)
usado na construção e manutenção da Base de Conhecimento do UniBOT (UEG).

Pipeline completo em 4 etapas:
  1. Extração principal de texto e tabelas via Microsoft MarkItDown.
  2. Detecção automática via PyMuPDF de páginas digitalizadas/escaneadas
     (pouco texto nativo + imagem/desenho extenso) e renderização em PNG (150-250 DPI).
  3. OCR automático:
     - Windows 10/11: motor nativo WinRT (ocr_windows.ps1, idioma pt-BR — sem instalar Tesseract).
     - Linux / macOS: fallback automático para Tesseract CLI (`tesseract -l por`).
  4. Mesclagem inteligente do texto OCR nos arquivos .md prontos para subir
     na pasta "Base de Conhecimento (MarkDown)" do Google Drive.

Exemplos de uso:
  python converter_pdfs_ocr.py ./pdfs -o ./markdown
  python converter_pdfs_ocr.py ./pdfs -o ./markdown --recursivo
  python converter_pdfs_ocr.py edital_escaneado.pdf -o ./markdown
"""

from __future__ import annotations

import argparse
from collections import defaultdict
import hashlib
import json
from pathlib import Path
import platform
import shutil
import subprocess
import sys
import tempfile

SCRIPT_DIR = Path(__file__).resolve().parent
WIN_OCR_SCRIPT = SCRIPT_DIR / "ocr_windows.ps1"


def import_dependencies():
    try:
        from markitdown import MarkItDown
    except ImportError:
        print(
            "ERRO: pacote 'markitdown' nao encontrado.\n"
            "Instale as dependencias com:\n"
            '    pip install -r requirements.txt',
            file=sys.stderr,
        )
        sys.exit(2)

    try:
        import pymupdf
    except ImportError:
        print(
            "ERRO: pacote 'pymupdf' nao encontrado.\n"
            "Instale as dependencias com:\n"
            "    pip install -r requirements.txt",
            file=sys.stderr,
        )
        sys.exit(2)

    return MarkItDown, pymupdf


def has_large_image(page, pymupdf) -> bool:
    """Retorna True se alguma imagem na pagina ocupar >= 25% da area total."""
    page_area = abs(page.rect.width * page.rect.height)
    if page_area <= 0:
        return False

    for img in page.get_images(full=True):
        xref = img[0]
        try:
            for rect in page.get_image_rects(xref):
                if abs(rect.width * rect.height) / page_area >= 0.25:
                    return True
        except Exception:
            pass

    for block in page.get_text("dict", flags=pymupdf.TEXT_PRESERVE_IMAGES).get("blocks", []):
        if block.get("type") == 1:
            bbox = block.get("bbox")
            if bbox:
                area = abs((bbox[2] - bbox[0]) * (bbox[3] - bbox[1]))
                if area / page_area >= 0.25:
                    return True
    return False


def extract_embedded_images(pymupdf, pdf_path: Path, img_dir: Path) -> dict[int, list[str]]:
    """Extrai imagens embutidas deduplicadas por hash SHA-256 (opcional)."""
    written_by_page: dict[int, list[str]] = {}
    doc = pymupdf.open(str(pdf_path))
    try:
        for page_index, page in enumerate(doc):
            page_num = page_index + 1
            seen: set[bytes] = set()
            raw_images: list[tuple[bytes, str]] = []

            for img in page.get_images(full=True):
                try:
                    info = doc.extract_image(img[0])
                    data = info.get("image") or b""
                    if data:
                        raw_images.append((data, (info.get("ext") or "png").lower()))
                except Exception:
                    continue

            for block in page.get_text("dict", flags=pymupdf.TEXT_PRESERVE_IMAGES).get("blocks", []):
                if block.get("type") == 1:
                    data = block.get("image") or b""
                    if data:
                        raw_images.append((data, (block.get("ext") or "png").lower()))

            page_files = []
            idx = 1
            for data, ext in raw_images:
                digest = hashlib.sha256(data).digest()
                if digest in seen:
                    continue
                seen.add(digest)
                img_dir.mkdir(parents=True, exist_ok=True)
                fname = f"page{page_num:03d}_img{idx:03d}.{ext}"
                (img_dir / fname).write_bytes(data)
                page_files.append(fname)
                idx += 1

            if page_files:
                written_by_page[page_num] = page_files
    finally:
        doc.close()
    return written_by_page


def build_image_appendix(written_by_page: dict[int, list[str]]) -> str:
    if not written_by_page:
        return ""
    lines = ["", "## Extracted Images", ""]
    for page_num in sorted(written_by_page):
        lines.append(f"### Page {page_num}")
        lines.append("")
        for name in written_by_page[page_num]:
            lines.append(f"![{name}](img/{name})")
        lines.append("")
    return "\n".join(lines).rstrip() + "\n"


def detect_ocr_engine(requested: str) -> str:
    if requested == "none":
        return "none"
    if requested == "windows":
        return "windows"
    if requested == "tesseract":
        return "tesseract"
    # Modo auto
    if platform.system().lower() == "windows" and WIN_OCR_SCRIPT.exists():
        return "windows"
    if shutil.which("tesseract"):
        return "tesseract"
    return "none"


def run_windows_ocr(manifest_path: Path, lang_tag: str) -> None:
    cmd = [
        "powershell",
        "-NoProfile",
        "-ExecutionPolicy",
        "Bypass",
        "-File",
        str(WIN_OCR_SCRIPT),
        "-ManifestPath",
        str(manifest_path),
        "-LanguageTag",
        lang_tag,
    ]
    res = subprocess.run(cmd, text=True)
    if res.returncode != 0:
        raise RuntimeError(f"ocr_windows.ps1 retornou codigo {res.returncode}")


def run_tesseract_ocr(manifest: list[dict], tess_lang: str) -> None:
    tess = shutil.which("tesseract")
    if not tess:
        raise RuntimeError(
            "Tesseract nao encontrado no PATH. Instale tesseract-ocr + tesseract-ocr-por "
            "(ou rode no Windows com --ocr windows)."
        )
    total = len(manifest)
    for i, item in enumerate(manifest, 1):
        img_path = Path(item["image_path"])
        out_path = Path(item["out_path"])
        out_path.parent.mkdir(parents=True, exist_ok=True)
        res = subprocess.run(
            [tess, str(img_path), "stdout", "-l", tess_lang, "--psm", "3"],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="ignore",
        )
        text = res.stdout.strip() if res.returncode == 0 else ""
        out_path.write_text(text, encoding="utf-8")
        if i % 25 == 0 or i == total:
            print(f"OCR progresso: {i} / {total}")


def safe_stem(pdf_path: Path) -> str:
    """Remove espacos/pontos finais que causam erro de pasta no Windows."""
    cleaned = pdf_path.stem.strip().rstrip(".")
    return cleaned or "documento"


def collect_pdfs(input_path: Path, recursive: bool) -> list[Path]:
    if input_path.is_file():
        if input_path.suffix.lower() != ".pdf":
            print(f"ERRO: arquivo nao e .pdf: {input_path}", file=sys.stderr)
            sys.exit(3)
        return [input_path]
    it = input_path.rglob("*") if recursive else input_path.iterdir()
    return sorted(p for p in it if p.is_file() and p.suffix.lower() == ".pdf")


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Converte PDFs (nativos, hibridos e escaneados com OCR) para Markdown (.md) pronto para o UniBOT."
    )
    parser.add_argument("entrada", help="Caminho para um arquivo .pdf ou pasta contendo PDFs")
    parser.add_argument(
        "-o",
        "--saida",
        help="Pasta de destino dos arquivos .md (padrao: <entrada>/markdown)",
    )
    parser.add_argument(
        "--recursivo",
        action="store_true",
        help="Procurar PDFs tambem em subpastas",
    )
    parser.add_argument(
        "--ocr",
        choices=["auto", "windows", "tesseract", "none"],
        default="auto",
        help="Motor de OCR para paginas escaneadas (padrao: auto = WinRT no Windows, Tesseract no Linux/Mac)",
    )
    parser.add_argument(
        "--idioma-win",
        default="pt-BR",
        help="Idioma do OCR nativo do Windows (padrao: pt-BR)",
    )
    parser.add_argument(
        "--idioma-tesseract",
        default="por",
        help="Idioma do Tesseract no Linux/macOS (padrao: por)",
    )
    parser.add_argument(
        "--dpi",
        type=int,
        default=250,
        help="DPI alvo para renderizacao de paginas escaneadas (padrao: 250)",
    )
    parser.add_argument(
        "--extrair-imagens",
        action="store_true",
        help="Cria uma subpasta por documento contendo img/ e secao 'Extracted Images'",
    )
    args = parser.parse_args()

    input_path = Path(args.entrada).resolve()
    if not input_path.exists():
        print(f"ERRO: caminho nao encontrado: {input_path}", file=sys.stderr)
        return 3

    MarkItDown, pymupdf = import_dependencies()
    pdfs = collect_pdfs(input_path, args.recursivo)
    if not pdfs:
        print(f"ERRO: nenhum arquivo .pdf encontrado em {input_path}", file=sys.stderr)
        return 3

    default_out = (input_path.parent / "markdown") if input_path.is_file() else (input_path / "markdown")
    out_root = Path(args.saida).resolve() if args.saida else default_out
    out_root.mkdir(parents=True, exist_ok=True)

    engine = detect_ocr_engine(args.ocr)
    print(f"PDFs encontrados: {len(pdfs)} | Saida: {out_root} | Motor OCR: {engine}")

    md_converter = MarkItDown()
    md_paths_by_pdf: dict[Path, Path] = {}
    ocr_manifest: list[dict] = []
    failed: list[str] = []

    with tempfile.TemporaryDirectory(prefix="unibot_ocr_") as tmp:
        tmp_dir = Path(tmp)
        pages_dir = tmp_dir / "ocr_pages"
        text_dir = tmp_dir / "ocr_text"
        pages_dir.mkdir(parents=True, exist_ok=True)
        text_dir.mkdir(parents=True, exist_ok=True)

        # ETAPA 1 & 2: Conversao MarkItDown + deteccao/renderizacao de paginas escaneadas
        for pdf_idx, pdf_path in enumerate(pdfs):
            if pdf_path.stat().st_size == 0:
                print(f"[SKIP] Arquivo vazio (0 bytes): {pdf_path.name}")
                failed.append(f"{pdf_path.name} (0 bytes)")
                continue

            stem = safe_stem(pdf_path)
            rel_parent = Path(".") if input_path.is_file() else pdf_path.relative_to(input_path).parent

            if args.extrair_imagens:
                doc_dir = out_root / rel_parent / stem
                doc_dir.mkdir(parents=True, exist_ok=True)
                md_path = doc_dir / f"{stem}.md"
            else:
                target_dir = out_root / rel_parent
                target_dir.mkdir(parents=True, exist_ok=True)
                md_path = target_dir / f"{stem}.md"

            try:
                res = md_converter.convert(str(pdf_path))
                text = (res.text_content or "").rstrip("\n")
                appendix = ""
                if args.extrair_imagens:
                    written = extract_embedded_images(pymupdf, pdf_path, doc_dir / "img")
                    appendix = build_image_appendix(written)
                full_md = f"{text}\n{appendix}" if appendix else f"{text}\n"
                md_path.write_text(full_md, encoding="utf-8")
                md_paths_by_pdf[pdf_path] = md_path
            except Exception as exc:
                print(f"[ERRO] MarkItDown falhou em {pdf_path.name}: {exc}", file=sys.stderr)
                failed.append(f"{pdf_path.name} ({exc})")
                continue

            # Analisar paginas para detectar escaneamentos / imagens extensas
            if engine != "none":
                try:
                    doc = pymupdf.open(str(pdf_path))
                    total_pages = len(doc)
                    page_texts = [p.get_text("text").strip() for p in doc]
                    is_fully_scanned = total_pages > 0 and all(len(t) < 20 for t in page_texts)

                    ocr_pages_count = 0
                    for page_idx, page in enumerate(doc):
                        txt = page_texts[page_idx]
                        imgs = len(page.get_images())
                        drawings = len(page.get_drawings())

                        needs_ocr = False
                        if len(txt) < 20 and (imgs > 0 or drawings > 0):
                            needs_ocr = True
                        elif len(txt) < 150 and imgs > 0 and has_large_image(page, pymupdf):
                            needs_ocr = True

                        if not needs_ocr:
                            continue

                        page_num = page_idx + 1
                        max_pts = max(page.rect.width, page.rect.height, 1)
                        dpi = min(args.dpi, int(3200 * 72 / max_pts))
                        dpi = max(dpi, 150)
                        pix = page.get_pixmap(dpi=dpi)

                        img_path = pages_dir / f"doc{pdf_idx:04d}_p{page_num:04d}.png"
                        out_txt = text_dir / f"doc{pdf_idx:04d}_p{page_num:04d}.txt"
                        pix.save(str(img_path))

                        ocr_manifest.append(
                            {
                                "pdf_path": str(pdf_path),
                                "pdf_name": pdf_path.name,
                                "pdf_stem": stem,
                                "page_num": page_num,
                                "total_pages": total_pages,
                                "is_fully_scanned": is_fully_scanned,
                                "image_path": str(img_path),
                                "out_path": str(out_txt),
                            }
                        )
                        ocr_pages_count += 1
                    doc.close()
                    tag = f" (+{ocr_pages_count} pag. para OCR)" if ocr_pages_count else ""
                    print(f"[OK] {pdf_path.name} -> {md_path.name}{tag}")
                except Exception as exc:
                    print(f"[AVISO] Falha ao inspecionar OCR em {pdf_path.name}: {exc}", file=sys.stderr)
            else:
                print(f"[OK] {pdf_path.name} -> {md_path.name}")

        # ETAPA 3: Executar OCR em lote se houver paginas digitalizadas
        if ocr_manifest:
            unique_pdfs = len({m["pdf_path"] for m in ocr_manifest})
            print(f"\nExecutando OCR ({engine}) em {len(ocr_manifest)} pagina(s) de {unique_pdfs} PDF(s)...")
            manifest_path = tmp_dir / "ocr_manifest.json"
            manifest_path.write_text(json.dumps(ocr_manifest, ensure_ascii=False, indent=2), encoding="utf-8")

            if engine == "windows":
                run_windows_ocr(manifest_path, args.idioma_win)
            elif engine == "tesseract":
                run_tesseract_ocr(ocr_manifest, args.idioma_tesseract)

            # ETAPA 4: Mesclar texto OCR nos arquivos .md correspondentes
            by_pdf: dict[str, list[dict]] = defaultdict(list)
            for item in ocr_manifest:
                by_pdf[item["pdf_path"]].append(item)

            merged = 0
            for pdf_str, items in sorted(by_pdf.items()):
                items.sort(key=lambda x: x["page_num"])
                md_path = md_paths_by_pdf.get(Path(pdf_str))
                if not md_path or not md_path.exists():
                    continue

                stem = items[0]["pdf_stem"]
                is_fully_scanned = items[0]["is_fully_scanned"]
                total_pages = items[0]["total_pages"]

                existing = md_path.read_text(encoding="utf-8")
                marker = "\n## Extracted Images"
                if marker in existing:
                    idx = existing.index(marker)
                    body_part = existing[:idx].strip()
                    images_part = existing[idx:].lstrip("\n")
                elif existing.lstrip().startswith("## Extracted Images"):
                    body_part = ""
                    images_part = existing.lstrip()
                else:
                    body_part = existing.strip()
                    images_part = ""

                ocr_sections = []
                for item in items:
                    out_file = Path(item["out_path"])
                    ocr_txt = out_file.read_text(encoding="utf-8").strip() if out_file.exists() else ""
                    if not ocr_txt:
                        continue
                    if total_pages > 1:
                        ocr_sections.append(f"### Página {item['page_num']}\n\n{ocr_txt}")
                    else:
                        ocr_sections.append(ocr_txt)

                if not ocr_sections:
                    continue

                ocr_block = "\n\n".join(ocr_sections)
                if is_fully_scanned:
                    header = f"# {stem}\n\n> *Texto extraído via OCR a partir de PDF digitalizado.*\n\n"
                    new_body = header + ocr_block
                else:
                    ocr_heading = "## Conteúdo Extraído via OCR (Páginas Digitalizadas / Imagens)\n\n"
                    new_body = f"{body_part}\n\n{ocr_heading}{ocr_block}" if body_part else f"{ocr_heading}{ocr_block}"

                final_md = f"{new_body.rstrip()}\n\n{images_part.rstrip()}\n" if images_part else f"{new_body.rstrip()}\n"
                md_path.write_text(final_md, encoding="utf-8")
                merged += 1
                mode = "digitalizado" if is_fully_scanned else "hibrido"
                print(f"[OCR OK] {md_path.name} ({mode}, {len(ocr_sections)} pag.)")

            print(f"\nOCR integrado em {merged} arquivo(s) Markdown.")

    ok_count = len(md_paths_by_pdf)
    print(f"\nConcluido: {ok_count}/{len(pdfs)} PDF(s) convertidos em {out_root}")
    if failed:
        print(f"Falhas/Ignorados ({len(failed)}): {', '.join(failed)}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())

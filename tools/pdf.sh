#!/usr/bin/env bash
# pdf.sh -- installs and drives the tools for translating a PDF into a new,
# right-to-left (Persian and/or Arabic script) PDF.
#
# The work splits into three steps, and each one has its own option:
#   - pull the text, the page pictures, and the embedded images out of the
#     source PDF (--extract), hence a reader can see every page;
#   - read the text that sits inside images with OCR (--ocr);
#   - turn the translated HTML into the final PDF (--render), with a font
#     that shapes Persian letters and lays out right-to-left text.
#
# Usage:
#   pdf.sh --install                  install every needed package (needs
#                                     root; re-runs itself through sudo).
#   pdf.sh --uninstall                remove the packages --install added;
#                                     a package that was there before, or
#                                     that another package still needs,
#                                     stays.
#   pdf.sh --check                    list which tools and fonts are ready.
#   pdf.sh --extract <in.pdf> [<dir>] write per-page text, page pictures,
#                                     and embedded images (with
#                                     images/images.json naming where each
#                                     one sits) into <dir> (default:
#                                     <in>.pages next to the PDF).
#   pdf.sh --ocr <in.pdf> [<dir>] [--lang <codes>]
#                                     run OCR over the page pictures (made
#                                     by --extract when missing); <codes>
#                                     are tesseract language codes joined
#                                     with "+", default "eng".
#   pdf.sh --render <in.html> <out.pdf>
#                                     print an HTML file to PDF.

set -uo pipefail

# Loads `pod`, `sub_pod`, and the package handling behind --install and
# --uninstall.
. "$(dirname "$(readlink -f "$0")")/pod.sh"

# Declares the dependency steps that --install and --uninstall both run, in
# this order, one `pod` or `sub_pod` call per dependency (see `pod.sh`).
#
# The sub-pods follow the pods, sorted by how many installed packages use
# each one, least used first, hence one --uninstall pass frees as many as it
# can before the next pass.
declare_dependencies() {
    pod package_index
    pod poppler
    pod qpdf
    pod tesseract
    pod weasyprint
    pod pymupdf
    pod persian_fonts
    pod font_cache

    # Pillow lets Python scripts crop, flip, and measure the extracted
    # pictures; DejaVu Sans Mono draws code blocks.
    sub_pod dictionaries-common
    sub_pod emacsen-common
    sub_pod fontconfig
    sub_pod fonts-dejavu-core
    sub_pod fonts-noto-mono
    sub_pod hyphen-en-us
    sub_pod isympy3
    sub_pod libdatrie1
    sub_pod libgif7
    sub_pod libgpgmepp7
    sub_pod libgraphite2-3
    sub_pod libgumbo3
    sub_pod libjbig2dec0
    sub_pod libmujs3
    sub_pod libpangocairo-1.0-0
    sub_pod libpixman-1-0
    sub_pod libpoppler156
    sub_pod libqpdf30
    sub_pod libraqm0
    sub_pod libtesseract5
    sub_pod libthai0
    sub_pod libthai-data
    sub_pod libwebpdemux2
    sub_pod libxcb-render0
    sub_pod libxrender1
    sub_pod libzopfli1
    sub_pod poppler-data
    sub_pod python3-brotli
    sub_pod python3-bs4
    sub_pod python3-cffi
    sub_pod python3-cssselect
    sub_pod python3-cssselect2
    sub_pod python3-html5lib
    sub_pod python3-lz4
    sub_pod python3-mpmath
    sub_pod python3-munkres
    sub_pod python3-mupdf
    sub_pod python3-numpy-dev
    sub_pod python3-olefile
    sub_pod python3-pycparser
    sub_pod python3-pydyf
    sub_pod python3-pyphen
    sub_pod python3-soupsieve
    sub_pod python3-tinyhtml5
    sub_pod python3-ufolib2
    sub_pod python3-unicodedata2
    sub_pod python3-zopfli
    sub_pod python-tinycss2-common
    sub_pod tesseract-ocr-osd
    sub_pod unicode-data
    sub_pod isympy-common
    sub_pod libleptonica6
    sub_pod libmupdf27.0
    sub_pod libpangoft2-1.0-0
    sub_pod libwebpmux3
    sub_pod python3-fonttools
    sub_pod python3-lxml
    sub_pod python3-numpy
    sub_pod python3-pil
    sub_pod python3-sympy
    sub_pod python3-tinycss2
    sub_pod libcairo2
    sub_pod liblcms2-2
    sub_pod libopenjp2-7
    sub_pod libpango-1.0-0
    sub_pod python3-webencodings
    sub_pod libharfbuzz0b
}

# Page pictures are rendered at this many dots per inch; 300 keeps small
# print readable for OCR without making each picture huge.
RENDER_DPI=300

# MARK: Helpers.

# Prints the usage block at the top of this file.
print_usage() {
    sed -n '2,/^$/{s/^# \{0,1\}//;p}' "$0"
}

# Fails when the given input file does not exist.
require_file() {
    if [ ! -f "$1" ]; then
        echo "pdf.sh: no such file: $1" >&2
        exit 1
    fi
}

# Prints the page count of a PDF.
count_pages() {
    pdfinfo "$1" | awk '/^Pages:/ { print $2 }'
}

# MARK: Dependencies.

# Provides pdfinfo, pdftotext, pdftoppm, pdfimages, pdffonts, and pdfunite.
dependency_poppler() {
    manage_packages "$1" poppler-utils
}

# Repairs and/or merges PDFs that poppler refuses.
dependency_qpdf() {
    manage_packages "$1" qpdf
}

# Reads text inside images, with Persian and English language data.
dependency_tesseract() {
    manage_packages "$1" tesseract-ocr tesseract-ocr-fas tesseract-ocr-eng
}

# Prints HTML and CSS to PDF with full right-to-left shaping.
dependency_weasyprint() {
    manage_packages "$1" weasyprint
}

# Lets Python scripts read pages, images, and image positions; --extract
# relies on it for transparent images and `images.json`.
dependency_pymupdf() {
    manage_packages "$1" python3-pymupdf
}

# Shapes Persian letters: Vazirmatn for text, Noto Naskh Arabic as fallback.
dependency_persian_fonts() {
    manage_packages "$1" fonts-vazirmatn fonts-noto-core
}

# MARK: Options.

# Reports every tool, OCR language, and font the other options rely on.
check_tools() {
    local missing=0
    local tool
    for tool in pdfinfo pdftotext pdftoppm pdfimages pdfunite qpdf \
        tesseract weasyprint; do
        if command -v "$tool" >/dev/null 2>&1; then
            printf '  %-18s ready\n' "$tool"
        else
            printf '  %-18s MISSING\n' "$tool"
            missing=1
        fi
    done
    # Captures each listing first; `grep -q` stops reading early, which under
    # `pipefail` turns the writer's SIGPIPE into a failed pipe.
    local ocr_languages
    ocr_languages=$(tesseract --list-langs 2>/dev/null)
    local font_list
    font_list=$(fc-list : family 2>/dev/null)
    local lang
    for lang in fas eng; do
        if grep -qx "$lang" <<< "$ocr_languages"; then
            printf '  ocr %-14s ready\n' "$lang"
        else
            printf '  ocr %-14s MISSING\n' "$lang"
            missing=1
        fi
    done
    if ! command -v fc-list >/dev/null 2>&1; then
        printf '  %-18s MISSING (fonts cannot be checked)\n' "fontconfig"
        missing=1
    fi
    local font
    for font in "Vazirmatn" "Noto Naskh Arabic" "DejaVu Sans Mono"; do
        if grep -qiF "$font" <<< "$font_list"; then
            printf '  %-18s ready\n' "$font"
        else
            printf '  %-18s MISSING\n' "$font"
            missing=1
        fi
    done
    local module
    for module in pymupdf PIL; do
        if python3 -c "import $module" 2>/dev/null; then
            printf '  python %-11s ready\n' "$module"
        else
            printf '  python %-11s MISSING\n' "$module"
            missing=1
        fi
    done
    if [ "$missing" -ne 0 ]; then
        echo "pdf.sh: some tools are missing; run: pdf.sh --install" >&2
        return 1
    fi
}

# Writes per-page text, page pictures, and embedded images of a PDF.
extract_pdf() {
    local source_pdf=$1
    local out_dir=$2
    require_file "$source_pdf"
    require_command pdfinfo
    require_command pdftotext
    require_command pdftoppm
    require_command pdfimages
    rm -rf "$out_dir/images"
    mkdir -p "$out_dir/text" "$out_dir/pages" "$out_dir/images"

    local page_count
    page_count=$(count_pages "$source_pdf")
    echo "Extracting $page_count pages into $out_dir ..."

    # Writes each page's text, keeping the column layout, and its picture
    # under the same zero-padded page name.
    local page
    local page_name
    for ((page = 1; page <= page_count; page++)); do
        page_name=$(printf 'page-%03d' "$page")
        pdftotext -layout -f "$page" -l "$page" "$source_pdf" \
            "$out_dir/text/$page_name.txt"
        pdftoppm -r "$RENDER_DPI" -png -singlefile -f "$page" -l "$page" \
            "$source_pdf" "$out_dir/pages/$page_name"
    done

    # Saves embedded images, plus where each one sits on its page.
    if ! save_images "$source_pdf" "$out_dir/images"; then
        echo "pdf.sh: saving the embedded images failed" >&2
        exit 1
    fi
    pdfimages -list "$source_pdf" > "$out_dir/images/list.txt"

    echo "Done: $page_count text files, $(ls "$out_dir/images" | \
        grep -c '\.png$') images."
}

# Saves each embedded image once as a PNG, merging its soft mask (the
# separate transparency layer) back in, and writes `images.json`, which lists
# per page every placement as a box in PDF points from the top-left corner.
#
# The images are named `x<object number>.png`, since a logo repeated on many
# pages is one object in the PDF.
save_images() {
    require_command python3
    python3 - "$1" "$2" <<'PYTHON'
import json
import sys

import pymupdf

source_pdf, out_dir = sys.argv[1], sys.argv[2]
document = pymupdf.open(source_pdf)
saved = set()
placements = {}
for page in document:
    page_key = "page-%03d" % (page.number + 1)
    placements[page_key] = {
        "size": [round(page.rect.width, 1), round(page.rect.height, 1)],
        "images": [],
    }
    for info in page.get_images(full=True):
        xref, smask = info[0], info[1]
        name = "x%d.png" % xref
        if xref not in saved:
            pixmap = pymupdf.Pixmap(document, xref)
            if smask:
                # PyMuPDF may hand back a fully opaque alpha channel, hence
                # drop it before applying the real mask.
                if pixmap.alpha:
                    pixmap = pymupdf.Pixmap(pixmap, 0)
                pixmap = pymupdf.Pixmap(pixmap, pymupdf.Pixmap(document, smask))
            elif pixmap.n - pixmap.alpha > 3:
                pixmap = pymupdf.Pixmap(pymupdf.csRGB, pixmap)
            pixmap.save("%s/%s" % (out_dir, name))
            saved.add(xref)
        for rect in page.get_image_rects(xref):
            placements[page_key]["images"].append({
                "file": name,
                "box": [round(value, 1) for value in rect],
            })
with open("%s/images.json" % out_dir, "w") as handle:
    json.dump(placements, handle, indent=1)
PYTHON
}

# Runs OCR over every page picture, rendering the pictures first when
# --extract has not run yet.
ocr_pdf() {
    local source_pdf=$1
    local out_dir=$2
    local languages=$3
    require_file "$source_pdf"
    require_command tesseract
    if ! ls "$out_dir"/pages/page-*.png >/dev/null 2>&1; then
        extract_pdf "$source_pdf" "$out_dir"
    fi
    mkdir -p "$out_dir/ocr"

    local picture
    local page_name
    for picture in "$out_dir"/pages/page-*.png; do
        page_name=$(basename "$picture" .png)
        tesseract "$picture" "$out_dir/ocr/$page_name" \
            -l "$languages" 2>/dev/null
    done
    echo "OCR text written to $out_dir/ocr (languages: $languages)."
}

# Prints an HTML file to PDF with weasyprint.
render_pdf() {
    local source_html=$1
    local target_pdf=$2
    require_file "$source_html"
    require_command weasyprint
    weasyprint "$source_html" "$target_pdf"
    echo "Wrote $target_pdf"
}

# MARK: Entry point.

case "${1:-}" in
    --install)
        manage_dependencies install
        ;;
    --uninstall)
        manage_dependencies uninstall
        ;;
    --check)
        check_tools
        ;;
    --extract)
        if [ $# -lt 2 ]; then
            print_usage
            exit 1
        fi
        extract_pdf "$2" "${3:-${2%.*}.pages}"
        ;;
    --ocr)
        if [ $# -lt 2 ]; then
            print_usage
            exit 1
        fi
        source_pdf=$2
        shift 2
        out_dir="${source_pdf%.*}.pages"
        languages=eng
        while [ $# -gt 0 ]; do
            case "$1" in
                --lang)
                    languages=$2
                    shift 2
                    ;;
                *)
                    out_dir=$1
                    shift
                    ;;
            esac
        done
        ocr_pdf "$source_pdf" "$out_dir" "$languages"
        ;;
    --render)
        if [ $# -lt 3 ]; then
            print_usage
            exit 1
        fi
        render_pdf "$2" "$3"
        ;;
    *)
        print_usage
        exit 1
        ;;
esac

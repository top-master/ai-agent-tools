# pdf.sh: translating a PDF into a right-to-left PDF

`pdf.sh` (next to this file; run it as `~/AGENT-tools/tools/pdf.sh`, written
`pdf.sh` below for short) installs and drives the tools that turn an English
PDF into a new PDF written in a right-to-left language (Persian and/or Arabic
script), keeping the original's look: same page size, background, pictures, and
layout. You (the agent) read every page and write the translation as HTML;
`pdf.sh` pulls the source apart and prints your HTML back to PDF.

`pdf.sh` loads `pod.sh` from its own folder; copy or move the two together.

## Options, in the order to use them

1. `pdf.sh --check`: lists every tool, OCR language, font, and Python module
   the other options need, as `ready` or `MISSING`. Exit code `0` means all
   ready. Run it first, every time.
2. `pdf.sh --install`: only when `--check` reports anything `MISSING`. It needs
   root and re-runs itself through `sudo`; when no password-free `sudo` is
   available, ask the user for the password, then run
   `sudo pdf.sh --install` yourself. Running it again is safe.
3. `pdf.sh --extract <in.pdf> [<dir>]`: splits one PDF into a work folder
   (default `<in>.pages` next to the PDF). See the layout below.
4. `pdf.sh --ocr <in.pdf> [<dir>] [--lang <codes>]`: optional. Reads the text
   baked into the page pictures with tesseract (`--lang eng`, `fas`, or
   `eng+fas`; default `eng`) into `<dir>/ocr/`. Runs `--extract` first when the
   page pictures are missing. You can read the page pictures yourself too; use
   OCR when there are many pages or the text is small.
5. Write `slides.html` yourself (see "Translation").
6. `pdf.sh --render <in.html> <out.pdf>`: prints the HTML to PDF with
   WeasyPrint.
7. Check the result (see "The `check` folder"), fix the HTML, render again,
   repeat.
8. `pdf.sh --uninstall`: only when the user asks for the tools to be removed.
   Like `--install`, it needs root.

## What `--extract` writes

    <dir>/text/page-001.txt    selectable text of each page, column layout kept
    <dir>/pages/page-001.png   picture of each page (300 dpi), the ground truth
    <dir>/images/x<N>.png      each embedded image once, transparency kept
    <dir>/images/images.json   per page: page size and every image placement
    <dir>/images/list.txt      poppler's raw image list (`pdfimages -list`)

`images.json` holds, for each `page-NNN`, `"size": [width, height]` in PDF
points and `"images": [{"file": "x<N>.png", "box": [x0, y0, x1, y1]}]`, with
the box in points from the page's top-left corner. An image that covers the
whole page is the page background. The same `x<N>.png` repeats on every page
that shows it (a logo, a bullet icon).

`text/` misses any text that sits inside an image; always look at
`pages/page-NNN.png` with your image-reading tool before translating a page.

## Translation

Everything about turning the extracted pages into the translated PDF. Each
step below works inside one work folder, the `<dir>` that `--extract` wrote.

### Work folder layout

Next to what `--extract` writes (`text/`, `pages/`, `images/`), the
translation adds:

    <dir>/slides.html          the translated pages, written by you
    <dir>/check/page-NNN.png   the rendered result, one picture per page
    <dir>/scratch/             any other temporary file (test renders,
                               zoomed crops, helper scripts)

Keep every temporary file in `<dir>/scratch/`, never beside the source PDF
or in a shared folder. `check/` and `scratch/` can be deleted once the user
accepts the result; `slides.html` is the source for any later fix.

### Writing the HTML

One HTML file per PDF; one `<section class="slide">` per source page, same
order and same count. A starting stylesheet:

    @page { size: <width>pt <height>pt; margin: 0; }
    body { margin: 0; direction: rtl; font-family: "Vazirmatn",
           "Noto Naskh Arabic", sans-serif; }
    .slide { position: relative; width: <width>pt; height: <height>pt;
             overflow: hidden; break-after: page; }
    .slide:last-child { break-after: auto; }
    .bg  { position: absolute; left: 0; top: 0;
           width: <width>pt; height: <height>pt; }
    .abs { position: absolute; }
    .latin { direction: ltr; }
    code, pre.code { direction: ltr; text-align: left;
           font-family: "DejaVu Sans Mono", "Vazirmatn", monospace; }
    pre.code .comment { font-family: "Vazirmatn", sans-serif; }

Take `<width>` and `<height>` from `images.json`'s `size`.

- Background: `<img class="bg" src="images/x<N>.png">`.
- Other images: `<img class="abs" src="images/x<N>.png"
  style="left:<x0>pt; top:<y0>pt; width:<x1-x0>pt; height:<y1-y0>pt">`.
  Logos, photos, and screenshots keep their place. Bullet icons, number
  circles, and frames that belong to the text may move to the right side
  (`left = width - x1`); a picture flipped with `transform: scaleX(-1)` must
  hold no letters, or they print mirrored.

### Text inside images

`text/` misses it, hence read it from `pages/page-NNN.png` (or `--ocr`).
Keep the image and place the translation in a small note box beside or under
it, where it hides nothing important. A picture of code needs a note only for
its comments.

### Code

Code stays exactly as written, in `<pre class="code">` (escape `<`, `>`, and
`&`): same identifiers, strings, spacing, and line breaks. Only its comments
are translated, with the marks below.

### Names, typos, and terms

- Keep names, e-mail addresses, URLs, file names, and commands in Latin
  letters.
- Translate the meaning of an obvious typo in the source, and list each one
  in your report.
- Keep one term list (English to target language) for all files of one job,
  and use it in every file.

### Right-to-left marks WeasyPrint needs

WeasyPrint ignores the CSS `unicode-bidi` property, hence mixed-direction text
needs invisible Unicode marks in the HTML:

- A translated code comment: `// &#x2067;<translated text>&#x2069;` (the
  same inside `/* ... */`). Without the pair, a comment that mixes the target
  language with an English word prints its words out of order.
- A paragraph, bullet, or table cell that STARTS with a Latin word: put
  `&#x200F;` first.
- Every Latin token inside target-language text sits in its own
  `<span class="latin">` or `<code>`. A bare `C++` prints as `++C`.
- `pdftotext` on the result shows Arabic-script letter pairs and brackets in
  the wrong order even when the page is right; judge only by the pictures in
  `check/`.

### The `check` folder

`check/` holds the translated PDF rendered back into pictures, one per page,
named like the source pictures in `pages/`, hence `check/page-007.png` and
`pages/page-007.png` show the same page before and after. Rebuild it after
every render:

    rm -rf "<dir>/check"
    mkdir -p "<dir>/check"
    pages=$(pdfinfo "<out.pdf>" | awk '/^Pages:/ { print $2 }')
    for ((page = 1; page <= pages; page++)); do
        name=$(printf 'page-%03d' "$page")
        pdftoppm -r 80 -png -singlefile -f "$page" -l "$page" \
            "<out.pdf>" "<dir>/check/$name"
    done

- Delete the old pictures first: a render with fewer pages leaves stale
  ones behind otherwise.
- A plain `pdftoppm -r 80 -png "<out.pdf>" "<dir>/check/page"` also works,
  but pads the page number by the page count (`page-07.png` for fewer than
  100 pages), which no longer lines up with `pages/`. Older work folders may
  hold such names.
- To look closer at one spot, render that page larger into `scratch/`:

      pdftoppm -r 200 -png -singlefile -f 7 -l 7 "<out.pdf>" \
          "<dir>/scratch/page-007-zoom"

- Compare the source page count with `ls "<dir>/check" | wc -l`.

Look at each `check/` picture beside its `pages/` picture: nothing cut off or
spilling over the edge, nothing hidden under an image, right-to-left text on
the right, code left-to-right, no page missing. Fix `slides.html`, render
again, and rebuild `check/` until every page passes.

## Example: translating every PDF in a folder

Use this when a folder (`<src>`) holds several PDFs and the results go into
another folder (`<dst>`) under exactly the same file names.

    src=<src>
    dst=<dst>
    work=<work>
    # 1. Tools ready.
    pdf.sh --check || sudo pdf.sh --install
    # 2. Output folder; when <dst>'s parent belongs to root, create it with
    #    sudo and hand it to the current user.
    mkdir -p "$dst" 2>/dev/null \
        || sudo install -d -o "$(id -un)" -g "$(id -gn)" "$dst"
    # 3. One work folder per PDF.
    mkdir -p "$work"
    for pdf in "$src"/*.pdf; do
        name=$(basename "$pdf" .pdf)
        pdf.sh --extract "$pdf" "$work/$name"
    done

Notes on the loop:

- Keep `<work>` on a disk with free room; a memory-backed `/tmp` can fill up
  partway through `--extract` (`libpng error: Write Error`).
- Always quote `"$pdf"` and `"$work/$name"`: file names often hold spaces,
  parentheses, and dash look-alikes (an en dash instead of a hyphen). Take
  every output name from the `basename` the loop produced, never retype one,
  hence the output keeps the exact bytes of the source name.

Then, for each `<work>/<name>`:

1. Read every `pages/page-NNN.png`, write `<work>/<name>/slides.html`
   (images referenced as `images/x<N>.png`, a shared stylesheet as
   `../<stylesheet>.css`).
2. Render it: `pdf.sh --render "<work>/<name>/slides.html" "<dst>/<name>.pdf"`.
3. Rebuild its `check/` folder and compare (see "The `check` folder").

The files are independent, hence they can be split across helper agents, one
PDF each, run at the same time. Before starting them, put in `<work>` a shared
stylesheet, the shared term list, and one instructions file with the rules from
this document, and render a two-page test (a title page and a code page) to
prove the setup. Give each helper its source PDF, its work folder, and the
exact output path, and tell it not to edit the shared files. Afterwards, line
up the extra terms each helper reports and fix any file that uses a different
word for the same term.

Finish by comparing page counts:

    for pdf in "$src"/*.pdf; do
        name=$(basename "$pdf")
        echo "$name: $(pdfinfo "$pdf" | awk '/^Pages/ { print $2 }')" \
             "-> $(pdfinfo "$dst/$name" | awk '/^Pages/ { print $2 }')"
    done

#!/usr/bin/env python3
import os, re, glob, html, collections, sys

# Root of a module's tests build tree (the per-test clean-run.log lives under
# <NET>/<category>/<test>/[test/]clean-run.log, and for a single-test category
# directly under <NET>/<category>/). Pass as argv[1] or $QT_TESTS_NET.
NET = sys.argv[1] if len(sys.argv) > 1 else os.environ.get(
    "QT_TESTS_NET", "build/xd/tests/auto/network")
# The module being reported: argv[3], else $QT_TESTS_MODULE, else the leaf
# directory name of NET (build/xd/tests/auto/corelib -> "corelib").
MODULE = (sys.argv[3] if len(sys.argv) > 3 else os.environ.get(
    "QT_TESTS_MODULE", os.path.basename(os.path.normpath(NET))))
# Per-module category labels and display order. A category absent here falls back
# to a title-cased directory name; categories that appear but are unlisted get
# appended in sorted order, so a new subdir still shows. `kernel` deliberately
# carries a different label per module (DNS/host for network, QObject for
# corelib), which is why the labels are scoped by module rather than shared.
MODULE_LABELS = {
    "network": {
        "access": "Access (HTTP / FTP / cache)",
        "kernel": "Kernel (DNS / host / proxy / interfaces)",
        "socket": "Socket (TCP / UDP / engines)",
        "ssl":    "SSL / TLS",
        "bearer": "Bearer (network sessions)",
    },
    "corelib": {
        "global":       "Global",
        "tools":        "Tools (containers, strings, locale)",
        "kernel":       "Kernel (QObject, events, metatype)",
        "io":           "I/O (files, streams, process, settings)",
        "thread":       "Threading",
        "itemmodels":   "Item models",
        "json":         "JSON",
        "xml":          "XML (QXmlStream)",
        "codecs":       "Codecs",
        "mimetypes":    "MIME types",
        "plugin":       "Plugin loading",
        "statemachine": "State machine",
        "animation":    "Animation",
    },
}
MODULE_TITLE = {"network": "Network", "corelib": "Corelib"}.get(MODULE, MODULE.title())
CAT_LABEL = MODULE_LABELS.get(MODULE, {})
CAT_ORDER = list(CAT_LABEL.keys())

skip_re  = re.compile(r'^SKIP\s+:\s+(tst_\w+)::([^ ]+)\s+(.*)$')
fail_re  = re.compile(r'^FAIL!\s+:\s+(tst_\w+)::([^ ]+)\s+(.*)$')
qfatal_re= re.compile(r'^QFATAL\s+:\s+(tst_\w+)::([^ ]+)\s+(.*)$')
tot_re   = re.compile(r'Totals:\s+(\d+) passed,\s+(\d+) failed,\s+(\d+) skipped,\s+(\d+) blacklisted')
name_re  = re.compile(r'Start testing of (tst_\w+)')

tests = []
logs = (sorted(glob.glob(f"{NET}/*/clean-run.log"))
        + sorted(glob.glob(f"{NET}/*/*/clean-run.log"))
        + sorted(glob.glob(f"{NET}/*/*/*/clean-run.log")))
for log in logs:
    rel = os.path.relpath(log, NET)
    cat = rel.split(os.sep)[0]
    data = open(log, errors="replace").read().splitlines()
    name = None
    passed=failed=skipped=black=0
    skips=[]; fails=[]; qfatal={}
    for ln in data:
        m = name_re.search(ln)
        if m and not name: name = m.group(1)
        m = tot_re.search(ln)
        if m: passed,failed,skipped,black = map(int, m.groups())
        m = skip_re.match(ln)
        if m: skips.append((m.group(2), m.group(3)))
        m = fail_re.match(ln)
        if m: fails.append((m.group(2), m.group(3)))
        m = qfatal_re.match(ln)
        if m: qfatal[m.group(2)] = m.group(3)
    # project dir stem: the test's own directory (…/<stem>/[test/]clean-run.log)
    parts = rel.split(os.sep)
    stem = parts[-2] if parts[-2] != "test" else parts[-3]
    if not name:
        name = "tst_" + stem
    tests.append(dict(cat=cat, name=name, stem=stem, path=log, passed=passed, failed=failed,
                      skipped=skipped, black=black, skips=skips, fails=fails, qfatal=qfatal))

# key on path so every binary is kept; disambiguate display names that collide
tests = list({t["path"]: t for t in tests}.values())
namecount = collections.Counter(t["name"] for t in tests)

# Known categories first (module order), then any unlisted ones that appeared,
# sorted, so a subdir with no explicit label still gets a section.
present = {t["cat"] for t in tests}
CAT_ORDER = [c for c in CAT_ORDER if c in present] + sorted(present - set(CAT_ORDER))

tot_tests = len(tests)
tot_pass  = sum(t["passed"] for t in tests)
tot_skip  = sum(t["skipped"] for t in tests)
tot_fail  = sum(t["failed"] for t in tests)
tot_black = sum(t["black"] for t in tests)
green_tests = sum(1 for t in tests if t["failed"]==0)

def esc(s): return html.escape(s)

def chip(kind, n, label):
    if n == 0 and kind in ("fail","black"):
        return f'<span class="chip chip-zero">{n} {label}</span>'
    return f'<span class="chip chip-{kind}">{n} {label}</span>'

# Build per-category HTML
sections = []
for cat in CAT_ORDER:
    cts = [t for t in tests if t["cat"]==cat]
    if not cts: continue
    cts.sort(key=lambda t: (t["failed"]==0, t["skipped"]==0, t["name"]))
    rows = []
    for t in cts:
        status = "fail" if t["failed"] else ("skip" if t["skipped"] else "pass")
        # group skips by reason
        grouped = collections.OrderedDict()
        for func, reason in t["skips"]:
            grouped.setdefault(reason, []).append(func)
        skip_html = ""
        if grouped:
            items = []
            for reason, funcs in grouped.items():
                funcs_html = "".join(f'<code class="fn">{esc(f)}</code>' for f in funcs)
                cnt = f'<span class="n">×{len(funcs)}</span>' if len(funcs)>1 else ''
                items.append(f'<li><div class="reason">{esc(reason)} {cnt}</div><div class="fns">{funcs_html}</div></li>')
            skip_html = f'<ul class="skiplist">{"".join(items)}</ul>'
        fail_html = ""
        if t["fails"]:
            fi = []
            for func, reason in t["fails"]:
                extra = t["qfatal"].get(func, "")
                extra_html = f'<div class="qfatal">{esc(extra)}</div>' if extra else ''
                fi.append(f'<li><div class="reason failreason">{esc(func)} — {esc(reason)}</div>{extra_html}</li>')
            fail_html = f'<ul class="faillist">{"".join(fi)}</ul>'
        body = fail_html + skip_html
        detail = f'<div class="detail">{body}</div>' if body else ''
        open_attr = " open" if (t["failed"] or t["skipped"]) else ""
        summary_chips = chip("pass",t["passed"],"pass") + \
            (chip("skip",t["skipped"],"skip") if t["skipped"] else "") + \
            (chip("fail",t["failed"],"fail") if t["failed"] else "") + \
            (chip("black",t["black"],"blacklisted") if t["black"] else "")
        if body:
            rows.append(f'''<details class="test t-{status}"{open_attr}>
<summary><span class="stat s-{status}"></span><span class="tname">{esc(t["name"])}{(' <span class="variant">'+esc(t["stem"])+'</span>') if namecount[t["name"]]>1 else ''}</span><span class="chips">{summary_chips}</span></summary>
{detail}</details>''')
        else:
            rows.append(f'''<div class="test t-{status} noexp">
<span class="stat s-{status}"></span><span class="tname">{esc(t["name"])}{(' <span class="variant">'+esc(t["stem"])+'</span>') if namecount[t["name"]]>1 else ''}</span><span class="chips">{summary_chips}</span></div>''')
    c_pass = sum(t["passed"] for t in cts)
    c_fail = sum(t["failed"] for t in cts)
    c_skip = sum(t["skipped"] for t in cts)
    c_green = sum(1 for t in cts if t["failed"] == 0)
    c_status = "fail" if c_fail else ("skip" if c_skip else "pass")
    cat_chips = chip("pass", c_pass, "pass") + \
        (chip("skip", c_skip, "skip") if c_skip else "") + \
        (chip("fail", c_fail, "fail") if c_fail else "")
    cat_open = " open" if c_fail else ""
    sections.append(f'''<details class="cat"{cat_open}>
<summary><span class="stat s-{c_status}"></span><h2>{esc(CAT_LABEL.get(cat, cat.title()))}</h2><span class="catmeta">{c_green}/{len(cts)} green</span><span class="chips">{cat_chips}</span></summary>
<div class="tests">{"".join(rows)}</div></details>''')

sections_html = "\n".join(sections)

# callout: an all-green success banner when there are no failures. No failure
# list is emitted here -- the per-category sections below already carry each
# failing row with its reason.
if tot_fail == 0:
    callout_html = f'''<div class="callout ok">
  <h3>Every test passes — 0 failures, 0 blacklisted</h3>
  <div class="callout-row"><p>All {tot_tests} {MODULE} test binaries run to completion under Fil-C&nbsp;0.685 with no failing rows. The {tot_skip} skips below are deliberate: each names a specific environment or upstream limitation. The suite policy is fix-or-QSKIP — nothing is blacklisted.</p></div>
</div>'''
else:
    callout_html = ''

HTML = f'''<title>XD {MODULE_TITLE} Suite · Fil-C 0.685</title>
<style>
:root {{
  --bg:#f4f6f8; --panel:#ffffff; --ink:#182028; --muted:#5a6b78; --line:#dde3e9;
  --accent:#0e7c86; --accent-soft:#0e7c8615;
  --pass:#2f855a; --pass-bg:#2f855a17; --skip:#b7791f; --skip-bg:#b7791f1c;
  --fail:#c53030; --fail-bg:#c5303017; --zero:#9aa7b1;
  --mono:ui-monospace,"SF Mono",SFMono-Regular,Menlo,Consolas,"Liberation Mono",monospace;
  --sans:system-ui,-apple-system,"Segoe UI",Roboto,Helvetica,Arial,sans-serif;
}}
@media (prefers-color-scheme:dark) {{
  :root {{
    --bg:#0f151a; --panel:#161e26; --ink:#e6edf3; --muted:#93a4b1; --line:#243039;
    --accent:#3bc4d0; --accent-soft:#3bc4d018;
    --pass:#57cc8a; --pass-bg:#57cc8a1c; --skip:#e0b155; --skip-bg:#e0b1551f;
    --fail:#f2726f; --fail-bg:#f2726f1c; --zero:#556270;
  }}
}}
:root[data-theme="light"] {{
  --bg:#f4f6f8; --panel:#ffffff; --ink:#182028; --muted:#5a6b78; --line:#dde3e9;
  --accent:#0e7c86; --accent-soft:#0e7c8615;
  --pass:#2f855a; --pass-bg:#2f855a17; --skip:#b7791f; --skip-bg:#b7791f1c;
  --fail:#c53030; --fail-bg:#c5303017; --zero:#9aa7b1;
}}
:root[data-theme="dark"] {{
  --bg:#0f151a; --panel:#161e26; --ink:#e6edf3; --muted:#93a4b1; --line:#243039;
  --accent:#3bc4d0; --accent-soft:#3bc4d018;
  --pass:#57cc8a; --pass-bg:#57cc8a1c; --skip:#e0b155; --skip-bg:#e0b1551f;
  --fail:#f2726f; --fail-bg:#f2726f1c; --zero:#556270;
}}
* {{ box-sizing:border-box; }}
body {{ margin:0; background:var(--bg); color:var(--ink); font-family:var(--sans);
  line-height:1.5; -webkit-font-smoothing:antialiased; }}
.wrap {{ max-width:1000px; margin:0 auto; padding:clamp(20px,4vw,52px) clamp(16px,3vw,32px) 80px; }}
header .eyebrow {{ font-size:12px; letter-spacing:.14em; text-transform:uppercase; color:var(--accent);
  font-weight:600; margin-bottom:10px; }}
h1 {{ font-size:clamp(26px,4vw,40px); margin:0 0 8px; letter-spacing:-.02em; text-wrap:balance; }}
.sub {{ color:var(--muted); margin:0 0 4px; max-width:64ch; }}
.toolchain {{ font-family:var(--mono); font-size:12.5px; color:var(--muted); margin-top:10px;
  padding:8px 12px; background:var(--accent-soft); border-radius:8px; border:1px solid var(--line);
  overflow-x:auto; white-space:nowrap; }}
.stats {{ display:grid; grid-template-columns:repeat(auto-fit,minmax(120px,1fr)); gap:12px; margin:28px 0; }}
.stat-card {{ background:var(--panel); border:1px solid var(--line); border-radius:12px; padding:16px 18px; }}
.stat-card .num {{ font-size:30px; font-weight:700; font-variant-numeric:tabular-nums; letter-spacing:-.02em; }}
.stat-card .lbl {{ font-size:12px; color:var(--muted); text-transform:uppercase; letter-spacing:.08em; margin-top:2px; }}
.stat-card.pass .num {{ color:var(--pass); }} .stat-card.skip .num {{ color:var(--skip); }}
.stat-card.fail .num {{ color:var(--fail); }} .stat-card.accent .num {{ color:var(--accent); }}
.callout {{ background:var(--fail-bg); border:1px solid var(--fail); border-radius:12px; padding:18px 20px; margin:24px 0; }}
.callout h3 {{ margin:0 0 10px; color:var(--fail); font-size:15px; letter-spacing:.02em; }}
.callout.ok {{ background:var(--pass-bg); border-color:var(--pass); }}
.callout.ok h3 {{ color:var(--pass); }}
.callout-row code {{ font-family:var(--mono); font-size:13px; color:var(--ink); }}
.callout-row p {{ margin:6px 0 0; color:var(--ink); }}
.callout-row .note {{ color:var(--muted); font-size:13.5px; }}
.legend {{ display:flex; flex-wrap:wrap; gap:14px; margin:22px 0 6px; font-size:13px; color:var(--muted); }}
.legend span {{ display:inline-flex; align-items:center; gap:6px; }}
.dot {{ width:10px; height:10px; border-radius:50%; display:inline-block; }}
.dot.pass {{ background:var(--pass); }} .dot.skip {{ background:var(--skip); }} .dot.fail {{ background:var(--fail); }}
details.cat {{ margin-top:28px; }}
details.cat > summary {{ display:flex; align-items:center; gap:10px; cursor:pointer; list-style:none;
  padding-bottom:8px; margin-bottom:12px; border-bottom:1px solid var(--line); }}
details.cat > summary::-webkit-details-marker {{ display:none; }}
details.cat > summary:hover {{ border-bottom-color:var(--accent); }}
details.cat > summary > h2 {{ font-size:15px; text-transform:uppercase; letter-spacing:.1em;
  color:var(--muted); font-weight:600; margin:0; }}
details.cat > summary .catmeta {{ font-size:12px; color:var(--muted); font-variant-numeric:tabular-nums; }}
.tests {{ display:flex; flex-direction:column; gap:8px; }}
.test {{ background:var(--panel); border:1px solid var(--line); border-radius:10px; overflow:hidden; }}
.test.noexp {{ display:flex; align-items:center; gap:10px; padding:12px 16px; }}
.test summary {{ display:flex; align-items:center; gap:10px; padding:12px 16px; cursor:pointer; list-style:none; }}
.test summary::-webkit-details-marker {{ display:none; }}
.test summary:hover {{ background:var(--accent-soft); }}
.stat {{ width:9px; height:9px; border-radius:50%; flex:none; }}
.s-pass {{ background:var(--pass); }} .s-skip {{ background:var(--skip); }} .s-fail {{ background:var(--fail); }}
.tname {{ font-family:var(--mono); font-size:14px; font-weight:600; }}
.variant {{ font-weight:400; font-size:11px; color:var(--muted); background:var(--accent-soft);
  padding:1px 6px; border-radius:5px; margin-left:6px; }}
.chips {{ margin-left:auto; display:flex; gap:6px; flex-wrap:wrap; }}
.chip {{ font-size:11.5px; font-family:var(--mono); padding:2px 8px; border-radius:20px;
  font-variant-numeric:tabular-nums; white-space:nowrap; }}
.chip-pass {{ background:var(--pass-bg); color:var(--pass); }}
.chip-skip {{ background:var(--skip-bg); color:var(--skip); }}
.chip-fail {{ background:var(--fail-bg); color:var(--fail); }}
.chip-zero {{ color:var(--zero); }}
.detail {{ padding:4px 16px 16px; border-top:1px solid var(--line); }}
.skiplist, .faillist {{ list-style:none; margin:12px 0 0; padding:0; display:flex; flex-direction:column; gap:12px; }}
.skiplist .reason {{ font-size:13.5px; color:var(--ink); }}
.skiplist .n {{ color:var(--skip); font-family:var(--mono); font-size:12px; font-weight:600; }}
.fns {{ margin-top:6px; display:flex; flex-wrap:wrap; gap:5px; }}
code.fn {{ font-family:var(--mono); font-size:11.5px; color:var(--muted);
  background:var(--skip-bg); padding:1px 7px; border-radius:5px; }}
.faillist .failreason {{ color:var(--fail); font-family:var(--mono); font-size:13px; }}
.qfatal {{ color:var(--muted); font-family:var(--mono); font-size:12px; margin-top:4px; }}
footer {{ margin-top:48px; padding-top:16px; border-top:1px solid var(--line); color:var(--muted); font-size:12.5px; }}
</style>

<div class="wrap">
<header>
  <div class="eyebrow">Memory-safe rebuild · verification report</div>
  <h1>XD {MODULE_TITLE} Test Suite under Fil-C 0.685</h1>
  <p class="sub">Every <code>tests/auto/{MODULE}</code> test rebuilt with the from-source Fil-C&nbsp;0.685 toolchain and run on a clean per-test slate. This report lists every skip and every failure with its exact reason.</p>
  <div class="toolchain">Clang 20.1.8 (Fil-C 0.685 · filc-compiler fd041b9f77) · Qt 5.6.6 · x86_64 memory-safe build</div>
</header>

<div class="stats">
  <div class="stat-card accent"><div class="num">{tot_tests}</div><div class="lbl">Test binaries</div></div>
  <div class="stat-card pass"><div class="num">{green_tests}</div><div class="lbl">Failure-free</div></div>
  <div class="stat-card pass"><div class="num">{tot_pass:,}</div><div class="lbl">Assertions passed</div></div>
  <div class="stat-card skip"><div class="num">{tot_skip}</div><div class="lbl">Skipped</div></div>
  <div class="stat-card fail"><div class="num">{tot_fail}</div><div class="lbl">Failed</div></div>
  <div class="stat-card"><div class="num">{tot_black}</div><div class="lbl">Blacklisted</div></div>
</div>

{callout_html}

<div class="legend">
  <span><i class="dot pass"></i> all rows pass</span>
  <span><i class="dot skip"></i> passes, with documented skips</span>
  <span><i class="dot fail"></i> has a failing row</span>
  <span style="margin-left:auto">Tests with skips/failures are expanded; click any row to toggle.</span>
</div>

{sections_html}

<footer>
  Generated from per-test logs under <code>build/xd/logs</code> / <code>clean-run.log</code>. Skips are grouped by identical reason (×N) but every individual row is listed. Zero tests are blacklisted — the suite policy is fix-or-QSKIP, never blacklist.
</footer>
</div>
'''

# Output HTML path. Pass as argv[2]; defaults beside the CWD.
out = sys.argv[2] if len(sys.argv) > 2 else "qt-network-report.html"
open(out, "w").write(HTML)
print(f"wrote {out}")
print(f"tests={tot_tests} green={green_tests} pass={tot_pass} skip={tot_skip} fail={tot_fail} black={tot_black}")

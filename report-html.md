# HTML report rules

Rules for building a one-off `.html` report -- a human-readable page that
shows some analysis (a diff summary, a usage list, a scan result) and is NOT
committed to the repo, NOT a served route, and NOT an application endpoint.
The shared rule base redirects here whenever a turn is about to create such a
report. The report is a plain file written to disk (open it from a path), not
a published or hosted page.

## Never create a report in advance -- only on an explicit trigger

A report file is written ONLY when the user asks for one, or when a report
keyword fires (`report-start` / `report-review` / `report-end` / `report-new`,
per `report-review.md`). Do NOT create one speculatively, proactively, or "in
advance" of being asked:

- No mid-work scratch report, no "I'll build the page now so it's ready", no
  "just in case" summary file, no auto-emitting a `.html` the moment some
  results exist. Intermediate results belong in the reply, or in a plain
  scratch note under the job/tmp dir -- not in a `.html` report.
- A non-stop run's close is a REPLY that surfaces the held-back items (see
  `non-stop.md`); it writes to a report FILE only when a report window/file is
  already open (a `report-review` session, or a file a `report-start`/
  `report-new` established). Absent that, the close does not spawn a report
  file on its own.
- When several reports have already accreted, do not add another -- refresh the
  one the window is about (`report-review.md`); a fresh file needs an explicit
  `report-new`. One report per subject, written when the user wants to read it,
  not before.
- A direct user request to create a report ABOUT A SPECIFIC TOPIC (&ldquo;make an
  html report of X&rdquo;, &ldquo;report on this&rdquo;, &ldquo;create a report
  now&rdquo; right after discussing some scope) is its OWN standalone report:
  write a NEW file scoped to EXACTLY that topic. It is independent of any open
  `report-review` window and of `non-stop` -- do NOT merge it into the review
  report, do NOT touch the review file, and do NOT pull in `report-review` /
  `non-stop` session content (held-back items, run decisions, the session
  narrative, unrelated findings). Scope the report to what the user was just
  asking about and nothing else. This is the case that satisfies "a fresh file
  needs an explicit trigger": the user's explicit ask IS that trigger, so
  `report-new` is not required for it. The "refresh the window's report instead
  of adding another" rule above governs only writes DRIVEN BY `report-review` /
  `non-stop` (a `report-end;` refresh, a non-stop close), never a user's plain
  standalone request.

## Lead each part with the prompt portion it answers

A report exists to answer something the user asked, so by DEFAULT every report
context -- each section, file card, or `<details>` expandable -- OPENS with the
exact portion of the user's prompt that it addresses, then states what was done
about it and why. Three short labelled lines carry this, so the reader sees the
ask, the answer, and the reason together (this is the shape the deviations
report used, now the default for all reports):

- `You said` -- the user's OWN wording, trimmed to the relevant clause: not a
  paraphrase (the closest fit `You asked` / `You wanted` is fine). Colored from
  the palette's `Global` entry (class `gvar`).
- `I did` -- what actually shipped, or was done, in response to that clause.
  Colored from the palette's `String` entry (class `str`).
- `Why` -- the reason behind it: why it diverged, why that choice was made, the
  rationale. Colored from the palette's `Keyword` entry (class `kw`).

Name the palette ENTRY, never a hex value, so each label's color resolves from
the Colors table below and stays in sync if the scheme is ever retuned. Add no
new color CSS -- these three labels reuse classes the Colors section already
defines.

The page MUST also carry a three-key legend near the top -- it is a required
element, not optional -- exactly as the deviations report does: `You said` the
ask &nbsp;|&nbsp; `I did` what shipped &nbsp;|&nbsp; `Why` the reason, each key
drawn in its own entry's color (`Global`, `String`, `Keyword` respectively). The
legend is emitted whether or not a given part omits its `You said` line.

- EXCEPTION -- silence needs no quote: where the user said nothing that maps to
  a given part (a section you produced on your own initiative, a purely derived
  finding), the `You said` line may be OMITTED. Leaving it out is then a valid
  choice, never a gap to paper over with a stretched or invented quote; `I did`
  and `Why` still carry the part.

## Every part of the page collapses, and the buttons reach all of them

Each section, card, and note block of a report is a `<details>` (a review
window's notes too: `<details class="review" open>` with a `<summary>` title,
per `report-review.md`), never a `<div>` with a heading. The page's Expand All
and Collapse All buttons toggle every `<details>` on it, not only one class:

    function setAll(o){document.querySelectorAll('details').forEach(function(d){d.open=o;});}

A page that has none of these buttons yet gets them at the top, below the
title and the legend; a generated page gets them from its generator (see the
next section).

## A report that a project's script generates keeps that script's layout

When a project has a script that writes a kind of report (for a Qt test run,
`tools/qt/gen_report.py`; see `platforms/qt.md`), run that script to write the
page, and change the script when the page needs a change, never one generated
page by hand.

- Before deciding that no script writes a report, search for one:
  `find -L ~/AGENT-tools -name '*.py'`, and the project's own `tools/`.
- The script's layout and palette stand in for this file's Example and Colors
  sections. The rules here govern the hand-written regions the script carries
  over: the `You said`, `I did`, and `Why` lines, their legend, and the
  collapsible note blocks.

## A deviations report ends its list with `Solved Deviations`

A report that lists deviations (where the work departed from the prompt) holds
the open ones first, then a `Solved Deviations` section (a `<details>` like the
rest) with each deviation that got fixed later, or that the report never
listed and the work solved. Each card there keeps its `You said`, `I did` and
`Why` lines and adds a `Solved` line (colored from the palette's `Static`
entry, class `static`) saying what fixed it and the check that proves it. The
full rule lives in `non-stop.md` ("A report that lists deviations keeps a
`Solved Deviations` section").

## Where it goes

- Write the report into the project's `todo/` directory by default, because
  `todo/` is git-ignored -- the report is a throwaway artifact and must never
  land in tracked history. Put it elsewhere only when the user names a spot.
- Print the report's ABSOLUTE path near the END of the response, EVERY time a
  response created or changed that report file -- not only the first time. This
  is strict: any answer that writes, edits, regenerates, or refreshes the report
  MUST close with its absolute path (as the last thing before any trailing
  question), so the reader never has to hunt for where it lives. Mentioning the
  report by name in the prose is NOT enough; the path itself has to be there. A
  response that did not touch the file need not repeat the path.

## How it looks

- **Dark theme, colored per the Colors section.** The page is dark; code is
  syntax-colored with Qt Creator's "Default (dark)" scheme (see Colors). The
  page chrome (title, headings, buttons, file paths) draws bright accents from
  the same palette -- no flat gray prose text.
- **Collapsible files.** Each file is a `<details>` whose summary shows only its
  path (and hit count); every file is OPEN by default. Two buttons at the top,
  "Expand All" and "Collapse All", toggle all files at once.
- **Context, then wrap.** Each reported hit shows the 50 lines before and the
  50 lines after it as context. A file gets exactly ONE scroll box: contiguous
  hits merge, and non-adjacent ranges stay in that same box parted by a gap row
  (`tr.gap`, naming how many lines are hidden) -- never a second box. Long lines
  wrap (`white-space: pre-wrap` with `word-break`); a tall box scrolls inside
  itself rather than stretching the page.
- **Self-contained.** Inline all CSS and JS (no external fonts, scripts, or
  stylesheets) so the file opens straight from disk with no network.
- **Emit the Example verbatim.** The Example section below IS the template:
  copy it exactly and change ONLY the file paths, the file content (the
  highlighted code), and the line numbers. Everything else -- the CSS, the JS,
  the header, the buttons, the section and `<details>` structure, and the token
  classes -- stays byte-for-byte.

## Colors

The report colors the code with Qt Creator's "Default (dark)" scheme, taken
from `todo/default_copy.xml`. Base surfaces: the page body reuses the code
background `#000000` (the scheme's own background), and the default code text is
`Text` `#c5cfcf`. The
line-number column is `LineNumber` `#9c9c9c` on `#535353`; a highlighted (hit)
line's number switches to `CurrentLineNumber` `#a7a7be` bold.

Each token type maps to one CSS class colored from a `<style>` entry in the
XML:

| CSS class | XML style | Color | Highlights |
|---|---|---|---|
| `prep` | Preprocessor | `#8f8fff` | `#if` / `#define` / `#else` / `#endif` / `#include` directives |
| `cmt` | Comment | `#00b30b` | `//` and `/* ... */` comments |
| `dox` | Doxygen.Comment | `#737dd5` | `///` and `/*! ... */` doc comments |
| `doxtag` | Doxygen.Tag | `#5c6ed4` bold | doc tags such as `\brief`, `@def` |
| `str` | String | `#00c64f` | string and character literals |
| `num` | Number | `#1fafe3` | numeric literals |
| `kw` | Keyword / PrimitiveType / Overloaded Operator | `#cfcf00` | keywords, built-in types (`int`, `char`, `quintptr`, ...), overloaded operators |
| `type` | Type | `#ca7eff` | type names (classes, typedefs; e.g. `QMutex`) |
| `op` | Operator | `#dac9b6` | operators |
| `field` | Field | `#eead52` | class data members |
| `static` | Static | `#ea7fea` | static members |
| `gvar` | Global | `#e36200` | global variables and functions |
| `label` | Label | `#e77f00` | `goto` labels |

Styles the XML leaves without a foreground (`Local`, `Parameter`, `Function`,
`Punctuation`, `FunctionDefinition`) fall back to `Text` `#c5cfcf`;
`VirtualMethod` and `OutputArgument` are italic and `Declaration` is bold. When
a style name is not self-explanatory it means exactly what Qt Creator's
`TextEditor::TextStyle` means -- `Field` is a data member, `Static` a static
member, `Global` a file/global symbol, and `Declaration` the defining
occurrence of a name -- so match those meanings rather than guessing.

The report's two subjects are drawn on top of the scheme so they stand out:
the searched token gets the `Keyword` yellow `#cfcf00` bold on a dark-yellow
chip, and a second subject gets the `Preprocessor` blue-violet `#8f8fff` bold on
a dark-blue chip (here `QT_PTR_TRICKS` and `__FILC__`).

## Example

This is the template. Emit it VERBATIM -- only the file paths, the highlighted
file content, and the line numbers may differ from what appears here.

```html
<!doctype html><html lang="en"><head><meta charset="utf-8">
<title>QT_PTR_TRICKS &amp; raw __FILC__ usages</title><style>
:root{color-scheme:dark}
*{box-sizing:border-box}
body{margin:0;padding:26px;background:#000000;color:#c5cfcf;
     font:13.5px/1.55 'DejaVu Sans Mono',ui-monospace,Menlo,Consolas,monospace}
h1{color:#cfcf00;font-size:21px;margin:0 0 4px}
.sub{color:#e36200;margin:0 0 10px}
.legend{color:#8f8fff;margin:0 0 16px}
.legend .tr{color:#cfcf00;font-weight:bold}
.legend .fc{color:#8f8fff;font-weight:bold}
.controls{margin:0 0 22px}
.controls button{background:#161616;color:#eead52;border:1px solid #3a3a3a;
     border-radius:6px;padding:6px 13px;margin-right:8px;cursor:pointer;font:inherit}
.controls button:hover{background:#232323;color:#cfcf00}
h2{font-size:16px;border-bottom:2px solid #222;padding-bottom:6px;margin:30px 0 12px}
h2.h-tr{color:#cfcf00}
h2.h-fc{color:#ea7fea}
h2 .cnt{color:#e36200;font-size:13px}
details.file{margin:0 0 12px;border:1px solid #262626;border-radius:7px;background:#0e0e0e}
details.file>summary{cursor:pointer;padding:8px 12px;list-style:none;user-select:none}
details.file>summary::-webkit-details-marker{display:none}
details.file>summary::before{content:'\25B8 ';color:#e36200}
details.file[open]>summary::before{content:'\25BE '}
summary .path{color:#ea7fea;font-weight:bold;word-break:break-all}
summary .cnt{color:#eead52;font-weight:normal;font-size:12px;margin-left:8px}
.snip{background:#000000;border-top:1px solid #262626;max-height:1120px;overflow:auto}
tr.gap td{border-top:1px dashed #333;border-bottom:1px dashed #333}
tr.gap td.ln{color:#737dd5;background:#535353;text-align:center}
tr.gap td.code{color:#737dd5;background:#111;text-align:center;font-style:italic}
table{border-collapse:collapse;width:100%}
td{padding:0 8px;vertical-align:top}
td.ln{color:#9c9c9c;background:#535353;text-align:right;user-select:none;white-space:nowrap}
td.code{color:#c5cfcf;white-space:pre-wrap;word-break:break-word;width:100%}
tr.hit td.ln{color:#a7a7be;font-weight:bold}
.cmt{color:#00b30b}
.dox{color:#737dd5}
.doxtag{color:#5c6ed4;font-weight:bold}
.str{color:#00c64f}
.num{color:#1fafe3}
.kw{color:#cfcf00}
.type{color:#ca7eff}
.op{color:#dac9b6}
.prep{color:#8f8fff}
.field{color:#eead52}
.gvar{color:#e36200}
.tr{color:#cfcf00;font-weight:bold;background:#2b2b00;border-radius:3px;padding:0 2px}
.fc{color:#8f8fff;font-weight:bold;background:#1c1c40;border-radius:3px;padding:0 2px}
.foot{color:#1fafe3;margin-top:26px;border-top:1px solid #222;padding-top:12px}
</style></head><body>
<h1>QT_PTR_TRICKS &amp; raw __FILC__ usages</h1>
<p class="sub">git diff HEAD~ HEAD  ·  &lt;short hash&gt; &lt;subject&gt;</p>
<p class="legend"><span class="tr">QT_PTR_TRICKS</span>&nbsp; 1 usages &nbsp;|&nbsp; <span class="fc">__FILC__</span>&nbsp; 2 raw usages &nbsp;|&nbsp; 50 lines shown before and after each hit</p>
<div class="controls"><button onclick="setAll(true)">Expand All</button><button onclick="setAll(false)">Collapse All</button></div>
<section><h2 class="h-tr">QT_PTR_TRICKS usages <span class="cnt">1</span></h2><details open class="file"><summary><span class="path">src/example/tagged.h</span><span class="cnt">1 hit</span></summary><div class="snip"><table><tr class="row hit"><td class="ln">10</td><td class="code">#<span class="kw">if</span> <span class="tr">QT_PTR_TRICKS</span></td></tr><tr class="row"><td class="ln">11</td><td class="code">    <span class="kw">quintptr</span> val <span class="op">=</span> tag(node);          <span class="cmt">// packed pointer, fast path</span></td></tr><tr class="row"><td class="ln">12</td><td class="code">#<span class="kw">else</span>                                  <span class="cmt">// memory-safe compiler</span></td></tr><tr class="row"><td class="ln">13</td><td class="code">    <span class="type">QMapNode</span> <span class="op">*</span>val;                     <span class="cmt">// whole pointer kept intact</span></td></tr><tr class="row"><td class="ln">14</td><td class="code">    <span class="kw">quint8</span> m_color <span class="op">:</span> <span class="num">1</span>;</td></tr><tr class="row"><td class="ln">15</td><td class="code"><span class="prep">#endif</span></td></tr></table></div></details></section><section><h2 class="h-fc">raw __FILC__ usages <span class="cnt">2</span></h2><details open class="file"><summary><span class="path">src/example/alias.cpp</span><span class="cnt">2 hits</span></summary><div class="snip"><table><tr class="row"><td class="ln">42</td><td class="code"><span class="cmt">// keep the alias without a copy under Fil-C</span></td></tr><tr class="row hit"><td class="ln">43</td><td class="code">#<span class="kw">if</span> <span class="kw">defined</span>(<span class="fc">__FILC__</span>)</td></tr><tr class="row"><td class="ln">44</td><td class="code">    <span class="type">QByteArray</span> <span class="op">*</span>d <span class="op">=</span> data();              <span class="cmt">// decode keeps the capability</span></td></tr><tr class="row"><td class="ln">45</td><td class="code">    d<span class="op">-</span><span class="op">&gt;</span>offset <span class="op">=</span> <span class="op">-</span><span class="kw">qptrdiff</span>(encode(d)) <span class="op">-</span> <span class="num">0x10</span>;</td></tr><tr class="row"><td class="ln">46</td><td class="code"><span class="prep">#endif</span></td></tr><tr class="row"><td class="ln">47</td><td class="code"><span class="kw">const</span> <span class="kw">char</span> <span class="op">*</span>tag <span class="op">=</span> <span class="str">&quot;aliased&quot;</span>;</td></tr><tr class="gap"><td class="ln">&#8943;</td><td class="code">40 lines hidden (48&#8211;87)</td></tr><tr class="row hit"><td class="ln">88</td><td class="code">#<span class="kw">if</span> <span class="kw">defined</span>(<span class="fc">__FILC__</span>)</td></tr><tr class="row"><td class="ln">89</td><td class="code">    <span class="kw">return</span> decode(table, <span class="op">-</span>off);          <span class="cmt">// negative offset is a table index</span></td></tr><tr class="row"><td class="ln">90</td><td class="code"><span class="prep">#endif</span></td></tr></table></div></details></section>
<p class="foot">Colors follow Qt Creator's "Default (dark)" scheme; each file collapses to its path.</p>
<script>function setAll(o){document.querySelectorAll('details.file').forEach(function(d){d.open=o;});}</script>
</body></html>
```

## File diff and/or compare

Use this variant when the report's job is to SHOW A DIFF -- a before/after
compare of one or more files -- rather than a search hit-list. It keeps the same
page chrome as the search report above: the base CSS, the token classes, the
collapsible `<details>` per file, and the Expand/Collapse buttons all stay the
same. The changed lines are shown as a unified diff.

- **Reuse the palette; add NO color.** Every color on the page must already come
  from the Colors table above. The diff does NOT invent an "added green" or a
  "removed red": a changed line is flagged by a `+` / `-` marker in a gutter,
  and the marker borrows an existing token class -- a `+` wears the String green
  (`.str`), a `-` wears the Global orange (`.gvar`). The code on each line keeps
  its normal token coloring. The one structural (non-color) addition is a gutter
  cell class, `td.sign` (width and alignment only, no color of its own).
- **One `<details class="file">` per changed file**, its summary showing the
  path and the change counts (for example `+3 -1`); OPEN by default, with the
  same Expand All / Collapse All buttons.
- **Each line is a `<tr>`:** an added line is `<tr class="row add">`, a removed
  line `<tr class="row del">`, an unchanged context line `<tr class="row">`. The
  first cell is `<td class="sign">` holding the colored marker (`<span
  class="str">+</span>`, `<span class="gvar">-</span>`, or empty for context);
  then the line-number cell (`td.ln`); then `td.code`.
- **Context, then wrap:** the same rule as the search report -- show context
  around each change, keep ONE scroll box per file, merge adjacent ranges and
  part non-adjacent ones with a `tr.gap` row, and wrap long lines.

### Example

This is the template for a diff report. Emit it VERBATIM -- only the file paths,
the line content, the markers, and the line numbers may differ. It reuses the
search report's `<style>` unchanged except for the single `td.sign` rule.

```html
<!doctype html><html lang="en"><head><meta charset="utf-8">
<title>Diff: correct a comment</title><style>
:root{color-scheme:dark}
*{box-sizing:border-box}
body{margin:0;padding:26px;background:#000000;color:#c5cfcf;
     font:13.5px/1.55 'DejaVu Sans Mono',ui-monospace,Menlo,Consolas,monospace}
h1{color:#cfcf00;font-size:21px;margin:0 0 4px}
.sub{color:#e36200;margin:0 0 10px}
.legend{color:#8f8fff;margin:0 0 16px}
.controls{margin:0 0 22px}
.controls button{background:#161616;color:#eead52;border:1px solid #3a3a3a;
     border-radius:6px;padding:6px 13px;margin-right:8px;cursor:pointer;font:inherit}
.controls button:hover{background:#232323;color:#cfcf00}
h2{font-size:16px;border-bottom:2px solid #222;padding-bottom:6px;margin:30px 0 12px;color:#ea7fea}
h2 .cnt{color:#e36200;font-size:13px}
details.file{margin:0 0 12px;border:1px solid #262626;border-radius:7px;background:#0e0e0e}
details.file>summary{cursor:pointer;padding:8px 12px;list-style:none;user-select:none}
details.file>summary::-webkit-details-marker{display:none}
details.file>summary::before{content:'\25B8 ';color:#e36200}
details.file[open]>summary::before{content:'\25BE '}
summary .path{color:#ea7fea;font-weight:bold;word-break:break-all}
summary .cnt{color:#eead52;font-weight:normal;font-size:12px;margin-left:8px}
.snip{background:#000000;border-top:1px solid #262626;max-height:1120px;overflow:auto}
tr.gap td{border-top:1px dashed #333;border-bottom:1px dashed #333}
tr.gap td.ln{color:#737dd5;background:#535353;text-align:center}
tr.gap td.code{color:#737dd5;background:#111;text-align:center;font-style:italic}
table{border-collapse:collapse;width:100%}
td{padding:0 8px;vertical-align:top}
td.sign{padding:0 6px;text-align:center;user-select:none;white-space:nowrap}
td.ln{color:#9c9c9c;background:#535353;text-align:right;user-select:none;white-space:nowrap}
td.code{color:#c5cfcf;white-space:pre-wrap;word-break:break-word;width:100%}
.cmt{color:#00b30b}
.dox{color:#737dd5}
.str{color:#00c64f}
.num{color:#1fafe3}
.kw{color:#cfcf00}
.type{color:#ca7eff}
.op{color:#dac9b6}
.prep{color:#8f8fff}
.field{color:#eead52}
.gvar{color:#e36200}
.foot{color:#1fafe3;margin-top:26px;border-top:1px solid #222;padding-top:12px}
</style></head><body>
<h1>Diff: correct a comment</h1>
<p class="sub">git diff HEAD~ HEAD  ·  &lt;short hash&gt; &lt;subject&gt;</p>
<p class="legend">1 file changed &nbsp;|&nbsp; <span class="str">+1</span> <span class="gvar">-1</span> &nbsp;|&nbsp; context around each change</p>
<div class="controls"><button onclick="setAll(true)">Expand All</button><button onclick="setAll(false)">Collapse All</button></div>
<section><h2>Changed files <span class="cnt">1</span></h2><details open class="file"><summary><span class="path">src/example/widget.cpp</span><span class="cnt">+1 -1</span></summary><div class="snip"><table><tr class="row"><td class="sign"></td><td class="ln">40</td><td class="code"><span class="type">QStyle</span> <span class="op">*</span>s <span class="op">=</span> baseStyle();</td></tr><tr class="row del"><td class="sign"><span class="gvar">-</span></td><td class="ln">41</td><td class="code">    <span class="cmt">// Fil-C: base style is null.</span></td></tr><tr class="row add"><td class="sign"><span class="str">+</span></td><td class="ln">41</td><td class="code">    <span class="cmt">// Windows style is not built on this platform.</span></td></tr><tr class="row"><td class="sign"></td><td class="ln">42</td><td class="code">    <span class="kw">return</span> s;</td></tr></table></div></details></section>
<p class="foot">Colors follow Qt Creator's "Default (dark)" scheme; each file collapses to its path.</p>
<script>function setAll(o){document.querySelectorAll('details.file').forEach(function(d){d.open=o;});}</script>
</body></html>
```

## Decisions report -- group-expandable -> decision-expandable -> 2-column table

When the report's job is to log DECISIONS (a non-stop run's autonomous choices,
a review's resolutions, an audit's calls), shape it as NESTED collapsibles,
never a flat table of rows:

- Each GROUP of decisions -- a run, a phase, a session -- is its own
  collapsible `<details>` (the group-expandable), summary = the group label
  (for example `Run 2 -- thematic re-bucketing (tests / HTTP / SSL / Fil-C)`).
  Group-expandables are OPEN by default; newest group on top when the report
  accretes across runs (see `report-review.md` and `mode-non-stop.md`).
- INSIDE a group-expandable sit the decision-expandables: every SINGLE decision
  is its OWN nested `<details>`, summary = the decision headline (what was
  chosen). A group-expandable CONTAINS decision-expandables; never collapse
  several decisions into one, and never leave a decision as a bare table row.
  Decision-expandables are COLLAPSED by default, so the group reads as a
  scannable list of headlines that open to their detail.
- INSIDE a decision-expandable, lay the supporting detail as a TWO-column table
  that splits the width EQUALLY (`table-layout: fixed` with BOTH columns at
  `width: 50%`). The LEFT column holds the OPTIONS that were weighed: lead it
  with an inlined `Options` label in its accent color (NO separate label
  column), then each option -- `(a)`, `(b)`, ... -- described in FULL: what it
  concretely does and its trade-off, never a bare phrase like "hosted Postgres".
  The RIGHT column holds the `Why` -- which option was taken and the reasoning,
  with any risk or follow-up folded in. Inline the label into its own cell this
  way for every aspect SAVE the `Why`, whose cell is the decision's answer. No
  third column, and neither column may grow wider than the other.
- SINGLE-column exception: when an entry is not a real decision -- no options
  were weighed, it is a verification, an observation, or a note carrying only
  aspects like `Check`, `Risk`, or `Why` -- drop the two-column split and give it
  ONE full-width column instead of an empty or `N/A` Options cell. List each
  aspect as its own row: an inlined label (`Check`, `Risk`, ...) in its accent
  color, then that aspect's content. Use this only when there genuinely is no
  choice to show; a real decision always keeps the Options-vs-Why two columns.
- Keep the palette and chrome of the rest of this file: the same collapsible
  arrows and accents, and an Expand All / Collapse All pair that toggles BOTH
  the group- and the decision-expandables at once.

### Example

A minimal template: ONE group-expandable holding ONE decision-expandable with
its two-column table. Keep the palette (the comments name each color's Colors
entry); scale it up by adding more `details.dec` blocks inside the group, and
more `details.grp` groups above.

```html
<style>
details.grp>summary{color:#ea7fea;font-weight:bold;cursor:pointer;list-style:none} /* Static -- group label */
details.dec>summary{color:#00c64f;font-weight:bold;cursor:pointer;list-style:none} /* String -- decision headline */
table.kv{border-collapse:collapse;width:100%;table-layout:fixed}
table.kv td{border:1px solid #262626;padding:7px 9px;vertical-align:top;width:50%;word-break:break-word}
td.k{color:#eead52;font-weight:bold}  /* Field -- the aspect name */
td.v{color:#c5cfcf}                   /* Text  -- the content */
.opt{color:#8f8fff}                   /* Preprocessor -- the options weighed */
.warn{color:#e36200;font-weight:bold} /* Global -- a caveat / trade-off */
</style>
<details class="grp" open><summary>Phase 1 &mdash; pick the storage layer</summary>
  <details class="dec"><summary>Chose an embedded store over a hosted database</summary>
    <table class="kv">
      <tr>
        <td class="v"><span class="k">Options</span><br>
          <span class="opt">(a) embedded SQLite</span> &mdash; the whole database is one file the binary opens directly: no server to install, run, or secure, and it travels with the app; the cost is single-writer concurrency.<br>
          <span class="opt">(b) hosted Postgres</span> &mdash; a separate always-on server reached over the network: real concurrency, roles, and tooling, but an extra service to deploy, secure, and keep reachable.</td>
        <td class="v"><span class="k">Why</span> &mdash; took (a). The tool ships as one binary and must run offline, so an embedded store fits and drops a whole deployment dependency. <span class="warn">Trade-off:</span> no concurrent writers &mdash; acceptable for a single-user CLI.</td>
      </tr>
    </table>
  </details>
</details>
```

## Term tooltips -- one shared `showTip(build)`

A report is read by someone who may not know its jargon, so explain terms and
keywords in place with a hover/click tooltip rather than a wall of prose.
There is ONE shared tooltip element and ONE shared `showTip` function for the
whole page -- never a bespoke popup per term. A term marks itself with
`class="term"` and an inline handler that hands `showTip` a builder function:

    <span class="term" onclick="showTip(infoBlacklist)">blacklisted</span>

`showTip(build)` calls `build()` to get the tooltip BODY, then renders it by
these rules (so each term's copy lives in its own small builder, and the body
can be plain text, rich HTML, or a multi-slide explainer):

- **Plain string** -> shown as text (`textContent`), UNLESS it **starts with
  `<`**, in which case it is treated as **HTML** (`innerHTML`). The leading
  `<` is the only switch -- no flag argument.
- **Array of strings** -> a **slide deck**: the tooltip shows one slide at a
  time with clickable **dots** along the bottom to page through them. Each
  slide follows the same rule (leading `<` => HTML, else plain text).

Emit this block VERBATIM into the page's `<style>` and `<script>` (it is
self-contained -- no external anything, per the rest of this file), then write
one tiny `info*` builder per term. Colors come from the Colors table above.

```html
<style>
.term{color:#8f8fff;border-bottom:1px dashed #8f8fff;cursor:help}   /* Preprocessor blue-violet */
#tip{position:fixed;z-index:9999;display:none;max-width:380px;
     background:#0e0e0e;border:1px solid #3a3a3a;border-radius:7px;padding:10px 12px;
     color:#c5cfcf;box-shadow:0 6px 24px #000a;
     font:12.5px/1.5 'DejaVu Sans Mono',ui-monospace,Menlo,Consolas,monospace}
#tip .dots{text-align:center;margin-top:9px}
#tip .dot{display:inline-block;width:8px;height:8px;margin:0 4px;border-radius:50%;
     background:#3a3a3a;cursor:pointer}
#tip .dot.on{background:#cfcf00}                                    /* Keyword yellow = current slide */
</style>
<script>
// showTip(build): `build` is a function returning the tooltip BODY (or the body itself).
// Body = a string (HTML if it starts with '<', else plain text) OR an array of such strings
// (shown as slides with dot navigation). One shared #tip element serves every term.
function showTip(build){
  var body   = (typeof build === 'function') ? build() : build;
  var slides = Array.isArray(body) ? body : [body];
  var tip = document.getElementById('tip');
  if(!tip){ tip = document.createElement('div'); tip.id = 'tip';
            tip.onclick = function(e){ e.stopPropagation(); };   // clicks inside stay open
            document.body.appendChild(tip); }
  var i = 0;
  function paint(){
    tip.textContent = '';
    var slot = document.createElement('div');
    var s = slides[i];
    if(typeof s === 'string' && s.charAt(0) === '<') slot.innerHTML  = s;   // '<' -> HTML
    else                                             slot.textContent = String(s);   // else plain
    tip.appendChild(slot);
    if(slides.length > 1){                                   // array -> dots along the bottom
      var dots = document.createElement('div'); dots.className = 'dots';
      slides.forEach(function(_, d){
        var dot = document.createElement('span');
        dot.className = 'dot' + (d === i ? ' on' : '');
        dot.onclick = function(e){ e.stopPropagation(); i = d; paint(); };
        dots.appendChild(dot);
      });
      tip.appendChild(dots);
    }
  }
  paint();
  tip.style.display = 'block';
  var a = window.event && (window.event.currentTarget || window.event.target);  // the term span
  if(a){ var r = a.getBoundingClientRect();
         tip.style.left = Math.max(8, Math.min(r.left, innerWidth - tip.offsetWidth - 12)) + 'px';
         tip.style.top  = (r.bottom + 6) + 'px'; }
}
// dismiss on an outside click or Escape (clicks on a term or inside the tip are kept open)
document.addEventListener('click', function(e){
  if(e.target.closest && (e.target.closest('#tip') || e.target.closest('.term'))) return;
  var t = document.getElementById('tip'); if(t) t.style.display = 'none';
});
document.addEventListener('keydown', function(e){
  if(e.key === 'Escape'){ var t = document.getElementById('tip'); if(t) t.style.display = 'none'; }
});

// --- one small builder per term; each RETURNS the body showTip renders ---
function infoBlacklist(){                 // plain text: no leading '<'
  return 'A BLACKLIST file makes testlib run a row but discard its failure -- a silent mask. Banned in XD.';
}
function infoSkip(){                       // HTML: leading '<'
  return '<b>QSKIP</b> openly skips a row and says <i>why</i> -- visible, unlike a blacklist.';
}
function infoEnvGated(){                    // array -> slides with dot navigation
  return [
    'Env-gated skip: skipped only when THIS box lacks a capability -- no root, no network interface, no internet, or one slow CPU core.',
    '<b>A capable CI still runs it.</b> The skip is conditional, not permanent -- the row is not abandoned.'
  ];
}
</script>
```

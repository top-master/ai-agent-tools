# Language: JavaScript

Rules for writing and editing JavaScript -- including the JavaScript that
TypeScript and JSX compile down to, and the single-file bundles a bundler emits.
Layered on top of the active platform rules. A platform that runs on JavaScript
redirects here through its top-of-file `Lang-rules:` line (for example
`platforms/extension.md` declares `Lang-rules: javascript`), so these rules
apply to that work as well.

## De-mangling a bundle: override the canonical name, never suffix it

A bundler (esbuild, webpack, rollup, ...) that merges many modules into one
scope renames every collision by appending a digit: `module` becomes `module2`,
`self` becomes `self2`, and `require` / `exports` / `init` / `global` grow
`2`, `3`, ... suffixes. Such a numbered name carries no meaning -- it only
records that the bundler had already seen the identifier. When you de-mangle,
prettify, or hand-maintain such a bundle, do NOT keep or reproduce them.

- Give the binding its plain, canonical name and let it OVERRIDE (shadow) the
  outer one: name it `module`, `self`, `exports`, `require` -- never `module2`
  or `self2`. Within its own scope the shadow is exactly what the code means, so
  the local name is the honest name.
- Only when an inner scope still needs the OUTER binding you shadowed, add an
  explicit alias for that outer one (for example `const hostSelf = self;` before
  the shadow, under a name that says what it is) and reference the alias. Add the
  alias only when a real use needs it -- never pre-emptively "just in case".
- The result reads as if the scope had been written by hand: `module` / `self`
  mean the local thing, and any genuinely-needed outer binding carries a name
  that says why it survived. There is never a bare `module2` left in the tree.

This is the general naming rule applied to one common case: a name states what
the binding IS, and a trailing digit that merely records bundler collision order
states nothing. `foo2`, `foo3`, ... are therefore banned as binding names -- if
two things in one scope both seem to deserve `foo`, one of them is really
something more specific, so name it that.

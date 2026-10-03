# Platform: extension

Lang-rules: javascript

Stack-specific addenda for browser-extension projects (Manifest V2
and/or V3: content scripts, background/service worker, injected page
scripts, and extension pages). Load this file in addition to
`../AGENTS.md` whenever a consumer's root `AGENTS.md` declares
`platform: extension`. Everything below is *added to* the generic
rules, never a replacement for one.

The `Lang-rules:` line above is binding: per `../AGENTS.md`, it makes
`lang/javascript.md` part of the active rule set — read and memorize it before
writing or editing any JavaScript here.

## Third-party libraries are vendored locally, never loaded from a remote URL

A browser extension's Content-Security-Policy blocks remote script
loads, and the store reviewers reject an extension that pulls code from
a remote host at run time. So every third-party dependency ships inside
the repository and loads from a local path, never from an `https://`
CDN URL at run time.

- Keep each dependency as its own file under a `vendor/` folder next to
  the pages that load it (for example `content/vendor/<lib>-v<major>.js`),
  and load it with a local `<script src="vendor/<lib>-v<major>.js">`
  before the code that consumes it. The manifest's own
  `content_scripts` and/or web-accessible lists reference the same local
  paths, in the same before-consumer order.
- To obtain a vendored copy, download the exact build from a package
  host (unpkg, jsdelivr, the npm tarball) and commit that file. "CDN"
  here means "fetch the build once and ship it", and/or is not a run-time
  remote load.
- Prefer the exact build the bundle already shipped (same version, and
  the same production and/or development flavor) so the vendored copy is
  byte-identical and behavior cannot drift.
- Every vendored file starts with a short note comment saying what it is,
  its version, and where it came from, so a later reader can tell our own
  code from a dependency at a glance.
- A vendored dependency is not our code: exclude the `vendor/` folder (and
  any other in-repo third-party folder) from repo-wide code audits that
  target first-party source, the same way `node_modules` is excluded.

## De-vendoring a bundle keeps the exact behavior

When splitting a pre-built bundle so its libraries load as separate
vendored files, the running bytes must not change in a way that alters
behavior. Redirect each library's entry to the vendored global and leave
every call site untouched, then remove only source proven unreachable.
Verify by loading the real pages' scripts into a headless DOM and
exercising them, since the extension host itself cannot be driven from a
unit test. Treat "it still parses" as necessary but never sufficient.

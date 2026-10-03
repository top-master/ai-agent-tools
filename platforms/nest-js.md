# Platform: nest-js

Stack-specific addenda for NestJS / TypeScript / Jest / yarn / TypeORM
/ React projects. Load this file in addition to `../AGENTS.md`
whenever a consumer's root `AGENTS.md` declares `platform: nest-js`.
Everything below is *added to* the generic rules — nothing here is
meant to *replace* a generic rule. All sections are pulled almost
verbatim from `transcoder-manager/src/shared/AGENTS.md`.

## Never run `verify:shared` — run the rest of the script by hand

AI-agents must never run `verify:shared` (nor `yarn verify:shared`,
`yarn run verify:shared`, the underlying
`node 3rd-party/automation/git-dependency-reuse.js`, or any alias
of it). It re-resolves the `src/shared` git-dependency against the
set version tag and can **check the shared folder out onto a
different commit than the one in your working tree right now** —
quietly undoing in-progress shared work and breaking every consumer
that imports the newer `shared/*` modules. This really happened once:
an agent ran it mid-task, shared jumped back to an older tag, and the
agent then took the now-missing `shared/features/*` files for a user
revert and spent several turns "reverting" healthy code.

What this means when you run package.json scripts:

- A script that **is** `verify:shared` (or whose whole body is it
  plus nothing else useful) — do not run it at all.
- A combined script that chains `verify:shared && <real work>`
  (e.g. `prestart:dev`, `prebuild`, `pretest`, `prejest`,
  `prestart`, `prestart:repl`, `prestart:debug`) — **do not call
  the script by name.** Run only the part that is not `verify:shared`
  yourself. For example, instead of `yarn prestart:dev`, run
  `yarn run migration && yarn run db:seed`; instead of `yarn build`
  (if it pre-hooks verify:shared through `prebuild`), run the
  `build:ui` / `check:ui-types` / `build:server` steps yourself.
- Yarn runs `pre<script>` hooks on its own. When a `pre*` hook has
  `verify:shared` in it, calling the base script fires it — so
  whenever the matching `pre*` hook includes `verify:shared`, call
  the base script's _inner commands_ directly instead of the base
  script.
- The person running `yarn install` / `start:dev` is the one in
  charge of keeping `src/shared` on the right commit. The agent
  assumes the checkout is already correct and never "refreshes" it.
- If shared really does look like it is on the wrong commit, STOP and
  tell the user — do not run `verify:shared` to fix it, and do not
  start reverting consumer code on the guess that the shared files
  were deleted on purpose.

## Testing & diagnostics — Jest + yarn

- When jest reports `A worker process has failed to exit gracefully and
has been force exited`, run it again with
  `JEST_DETECT_OPEN_HANDLES=1 ./yarn test`. The shared
  `src/shared/test/helpers/detect-open-handles.js` setup hook
  (wired in through `setupFilesAfterEnv` in `jest.config.ts`)
  prints a stack trace for every open handle keeping the worker alive,
  using the `why-is-node-running` package. The hook costs nothing when
  the env var is unset, so leave it off in normal runs.
- A clean `./yarn test` run prints no stray warnings or log lines.
  When code under test gives off diagnostics (logger output,
  `console.warn`, deferred git stderr, retry banners, etc.), the spec
  must check what came out — not just mute it. Spy on the logger
  boundary, record the calls, and write an `expect(...).toBe(...)`
  (or `.toEqual` / `.toMatch`) against the full captured text. A bare
  `mockImplementation(() => undefined)` with no follow-up check
  is not allowed: it hides bugs where the message text drifts or
  a new line shows up. If the message really does not matter, ask
  whether the production code should be printing it at all before
  you reach for a silent mock.
- When one `describe` block has many cases that all hit the same noisy
  path, pull the spy setup into a small `captureXxx()` helper next to
  the tests and reuse it — but each test still keeps its own
  `expect(...)` against the captured output. Shared helpers cut
  boilerplate; they do not replace each test's own checks.
- **Wait for the harness's `<task-notification>` reminder when a test
  run goes to the background — never start a watcher shell.** Long jest
  runs (especially `./yarn test --runInBand` or full-suite passes) get
  moved to background bash by the harness, which then fires a
  `<task-notification>` reminder when each one exits. Do NOT chain them
  with a polling shell — that watcher shell *itself* gets tracked as a
  background task. Stop after you launch the jest run(s), wait for the
  auto-notifications, and run any wrap-up (`tail`, summary, a second
  test command, etc.) as a fresh foreground bash call after the
  notifications come in.
- When a jest spec fails on your machine, run the relevant suite (or
  `./yarn test --runInBand`) yourself before pinging the user — pasting
  the error just makes them do work the test run already does. Run
  both suites first; only go back to the user if the run itself cannot
  surface the cause (e.g. a failure that reproduces solely on a
  platform you have no access to, after you have already inspected the
  relevant code for platform-specific breakage).
- After every test rerun, search the cache for React `act(...)` warnings
  before reporting the run as clean; a green `Tests: N passed` summary
  does not prove there were none. React prints them as `console.error`
  lines like `Warning: An update to <Component> inside a test was not
  wrapped in act(...)`, usually AFTER the spec that triggered them has
  already passed, so they are easy to miss in the summary and easy to
  leave behind on a machine (for example Windows) whose timing differs.
  Capture the run's FULL output into `./todo/test-result/<name>.log`
  (not a summary-only log; do not pass `--silent`, or the per-suite
  console output where these warnings live never reaches the cache),
  then grep it, e.g.
  `grep -nE "not wrapped in act|update to .* inside a test" ./todo/test-result/*.log`.
  Treat any match as a defect to fix: wrap the async state update in
  `act`, or cancel and/or await the timer or promise that updates after
  the test (see the JSDOM harness `dispose()` that cancels tracked
  timers), never as noise to mute. When no `./todo` folder exists, skip
  the cache step but still scan the run's live output for those lines.
- When testing is finished (`./yarn test` passes and no further testing
  is planned for the turn), finish by verifying that project's
  `./yarn start:dev` actually boots; a green test run does not prove it.
  A compile error, missing env, unreachable DB, taken port, or a broken
  UI-bundle build can still break it. Do this for BOTH repos the work
  touched, each in its own root. macOS has no `timeout` binary: launch
  `./yarn start:dev` as a BACKGROUND task redirected to a log, give it
  long enough to compile and boot (about 90 to 120 seconds cold), then
  `kill -INT` it and clean up. The real dev server it spawns is a plain
  `node main.js`, which `pkill -f "nest start"` does not match, so a
  port-based kill (`lsof -ti:<port> | xargs kill`) is the reliable
  backstop. Pass only when the log shows a real boot (for example `Nest
  application successfully started` and/or the server listening on its
  port) and is free of compile errors, `EADDRINUSE`, `Cannot find
  module`, or DB-connection failures. This is the LAST check of a
  testing turn, not a substitute for the test run.

## Formatting

- After each file change, run `./yarn format <changed-file>` on every
  file you changed (path relative to your working directory) so the
  working tree always matches the project's prettier rules.

## Core rules — helper file convention

If a file from the old logic holds only shared helper functions, put
that code in the `src/features` folder, in a `*-helpers.ts` file.

## Core rules — TypeScript type-shim drift

Never cover up a git-dependency's types (e.g. the `shared` package
symlinked under `src/shared`) with a local patch shim — no
`*-compat.d.ts` files that re-declare fields, no `declare module`
add-ons, no ambient interface merges, and no local casts that
exist only to add a property the upstream contract should already
expose. Those shims quietly hide upstream drift, so a stale or
half-built dependency starts looking healthy and the real fix keeps
getting put off. If TypeScript says a member is missing on a type
that clearly exists in the dependency's source, take that as a sign
the dependency's compiled output (e.g. `src/shared/dist`) is out of
date or the checkout has drifted from the source you are reading —
fix the build pipeline or the checkout, do not hide the symptom.
The same goes for runtime values: do not re-implement, polyfill, or
shadow exports the upstream package owns.

## Documentation — doc-comment placement above modifiers

Don't misplace doc comments and/or comments, for example, they
should NOT be after modifiers, like `const`, `let` or `@MyDecorator`.

## Database

- Seed default rows (permissions, roles, role/permission grants, and
  any other reference data) through TypeORM seeders, not through
  migrations. The seeder must stay idempotent, so running it again
  brings any environment to the same state. When a new default shows
  up, extend the seeder map (for example, the `*PermissionDescriptions()`
  returns and the role grants inside the permission seeder) and trust
  the seeder to apply it everywhere.
- Migrations are for schema changes and one-off data changes such as
  renames, backfills, or deleting replaced rows. Do not write a
  migration whose only job is to insert or grant a default the seeder
  already owns; if the seeder does not cover the default yet, add it
  there instead of reaching for a migration.
- Migrations must work across all the supported databases. Prefer the
  TypeORM `QueryRunner` helpers (`createTable`, `addColumn`,
  `dropColumn`, `createForeignKeys`, `createIndex`) and use portable
  SQL shapes such as `INSERT ... SELECT ... WHERE NOT EXISTS (...)` for
  conditional inserts.
- Avoid database-specific tricks in migrations: do not lean on
  MySQL-only `INSERT IGNORE`, `ON DUPLICATE KEY UPDATE`, backticks,
  or `ENGINE=...`; do not lean on Postgres-only `RETURNING`,
  `ON CONFLICT`, `::cast`, or schema-qualified names; do not
  lean on SQLite-only `WITHOUT ROWID` or `pragma`. Use plain
  column types (`varchar`, `int`, `bigint`, `timestamp`, `text`) and
  parameterized SQL with positional placeholders.
- When a change really cannot be written portably, branch on
  `queryRunner.connection.driver.options.type` and write one statement
  per supported driver instead of tying the whole migration to one
  database.

### Demo / seed credentials are per-consumer secrets

Every demo account string (email **and** password, plus any
extra fields the seeder uses to name it — domain literals,
display names, role names that re-encode the password's owner,
etc.) is a secret that belongs to the consumer repo it was
written in. They must NOT leave that repo.

The rules:

1. **Never put a demo account literal in `src/shared/`.** Every
   other repo in the family uses the shared package, so anything
   checked in there is in effect published to all of them. That
   includes string literals, exported constants, JSON fixtures,
   default config values, doc-comment examples that embed the real
   literal, and migration / seed files placed under the shared tree.
2. **Never re-export a consumer's demo account literal across
   repos.** A worker spec that imports `demoAccountsPassword` from
   the manager's seeder (or the other way around) is the same leak
   as pasting the literal into shared. Each repo owns its own seed
   secret; cross-repo callers must pass the value in through a
   parameter at runtime, not import it.
3. **Tests that need a demo credential pass it in.** Helpers in
   `src/shared/.../testing/` take `email` and `password` (and
   anything else credential-shaped) as parameters. The caller —
   always a consumer spec in the consumer repo — gives the
   value from its own seeder import. The helper itself sees only
   the parameter at runtime, never the literal at module load.
4. **Treat any new kind of account the same.** New roles, new demo
   users added to a seeder, oauth client secrets, fixture API
   tokens, signed JWT samples — all of these stay inside the
   consumer that wrote them. If a shared helper needs one, add a
   parameter, never a hardcoded fallback.
5. **Existing exports stay where they are.** When you find a
   `demoAccountsPassword` already exported from a consumer's
   `user.seeder.ts`, leave it there — it lives in the consumer's
   private surface. Do not "tidy" it into shared, even with the
   best refactoring intentions.

When you can't meet the rule because the shared test truly
needs a credential to run, stop and raise the conflict with
the user rather than quietly moving the literal into shared.

## Frontend → see `react.md`

The React / frontend rules that used to sit here now live in
`~/AGENT-tools/platforms/react.md`, shared with the standalone React
consumers. Read that file in addition to this one, and apply its
rule sections to this repo's React code (the `public/` React trees,
for example `src/public/` and `src/shared/public/`), not to
server-side code.

Two server-side page-serving rules stay here:

- Frontend pages with no file extension must be served through
  static-serving middleware and rewrites.
- Do not add controller-owned `sendFile(...)` routes for each page.

# Dir: 3rd-party/automation

The rules in this section apply **only** to files under
`3rd-party/automation/` — right now the git-dependency bootstrap
scripts (`git-dependencies.js`, `git-dependency-reuse.js`), any
companion helpers they import, and their `*.spec.ts` specs. The
general rules above also apply here, except where a rule below
clearly overrides one of them.

- These scripts must stay fully unaware of the project
  that uses them. Their code, comments, doc comments, log
  strings, error messages, default values, and tests must not
  name any consuming app, its repo, or its sibling — no
  `transcoder`, `manager`, `worker`, `shared` (as a project name
  rather than the imported package symbol), or other name
  that ties them to one consumer. The consumer's identity comes
  in through `package.json`'s `gitDependencies` block at runtime,
  never through hard-coded names in the scripts. When a
  fixture or example needs a real name, use neutral
  placeholders such as `consumer`, `dep`, or `example-pkg`.

# Dir: src/shared

The rules in this section apply **only** to files under
`src/shared/`. The general rules above also apply
here, except where a rule below clearly overrides one of them.

- Treat `src/shared/` as if it were its own published
  package, even though it is used through `paths` rather than
  as an installed module. Files under `src/shared/` must never
  import from anything outside that folder — no `../foo`
  traversal, no `src/<sibling>/...` reach-around, no
  consumer-only fixtures or helpers. Each file imports only
  other files under `src/shared/`, the workspace's installed
  dependencies, or Node built-ins. There is no top-level barrel
  `index.ts` at the shared root on purpose: consumers import
  the exact files they need (for example
  `shared/work-queue/work-request`), so the shared tree never
  grows a re-export surface someone has to keep up by hand.
- A change under `src/shared/` reaches every parallel app
  that uses the same checkout, so any turn that touches a
  `src/shared/` file is not done until each sibling consumer
  has been brought along. For every consumer checkout other than
  the current `PWD` repo (which is already being handled in
  place), grep its non-shared sources for the call sites the change
  affects, make whatever updates the new shared contract
  needs, and run that consumer's typecheck and the tests its
  touched call sites belong to. The current `PWD` consumer is
  the only one to skip as "already covered". Skip the
  whole follow-up only when the user's prompt clearly limits
  the change to the current `PWD` and asks for the other
  consumers to be left alone.

# Dir: src/public

The React rules for this folder moved to
`~/AGENT-tools/platforms/react.md` (its `## Core` through
`## Review Checklist` sections). Treat that file's rule sections as
if they were nested right here, applying only to files under
`src/public/`. The general rules above also apply here, except where
a `react.md` rule clearly overrides one of them.

# Dir: src/shared/public/components

The rules in this section apply **only** to files under
`src/shared/public/components/`. The general rules above also apply
here. This section tightens them to the high reuse bar these
components have to meet.

- Treat each file under `src/shared/public/components/` as a building
  block shipped to many unknown consumers. Source, props, defaults,
  doc comments, fixtures, and asserted text must not assume which app
  uses the component, and must not borrow names from one
  consumer's domain — role names, tag values, permission strings,
  feature labels, route fragments, and other consumer-flavored data
  belong in the consumer, not here.
- Pick neutral placeholders for examples and test data (`'admin'`,
  `'editor'`, `'staff'`, `'guest'`, `tagA`, `tagB`, `'one'`, `'two'`)
  instead of values that hint at one app's set
  of roles, tags, or accounts. A name that doubles as a sibling app's
  identifier is the tell — replace it.
- When a component really needs a domain-flavored value to act
  realistically, take it in as a prop or model field and let the
  test pass a neutral placeholder; the component file itself stays
  domain-free.
- Keep comments and doc comments inside this folder focused on what
  the component does in general. Phrases like "the consumer's
  account manager" or "the host app's permission catalog" are fine
  because they describe a general role the host plays; concrete repo
  or app names are not.

# Platform: react

Stack-specific addenda for React / TypeScript frontend code. Load
this file in addition to `../AGENTS.md` whenever a consumer's root
`AGENTS.md` declares `platform: react`. The `nest-js` platform also
points here for its repos' React trees (`src/public/` and the other
`public/` React trees), so a rule edit in this file reaches those
consumers too. Everything below is *added to* the generic rules;
nothing here is meant to *replace* a generic rule.

The rule wording below is carried verbatim from the former React
sections of `nest-js.md` (which pulled them almost verbatim from
`transcoder-manager/src/shared/AGENTS.md`). The older standalone
`REACT-AGENTS.md` draft is fully subsumed by these sections and by
the global rule base.

## Frontend

- Never use the browser's `window.confirm`, `confirm(...)`,
  `window.alert`, or `alert(...)` (nor `prompt(...)`). They are
  unstyled, block the event loop, and cannot be themed or tested. Use
  an in-app React dialog instead — the shared `ConfirmDialog`
  (`shared/public/components/dialogs/confirm-dialog`) for yes/no
  confirmations, or another `Dialog` subclass for richer cases. This is
  enforced by `no-record-of-unknown.spec.ts`, which scans the public
  trees for `confirm(` / `alert(`; keep that check passing.
- Do not create dialog helper files when inheritance can show the
  shared behavior better.
- Remove Angular-style filename suffixes from former public runtime code
  when nothing else clashes with the name.
- Keep frontend class names meaningful and unchanged when the urge to
  rename only really applies to filenames.
- Avoid repeating the same base filename across frontend modules when
  one merged module is cleaner.
- When splitting frontend code, prefer pulling out a class or service
  over hidden shared state.
- Before you add a new frontend abstraction, first check whether an
  existing class, base class, service, or helper module already covers
  the case.
- Wrap raw string route or URL literals in `route(...)`.
- For now `route(...)` returns the input unchanged.
- Use `route(...)` anyway so future runs can find and rewrite routes
  reliably.
- In `*.spec.ts` and `*.spec.tsx`, do not wrap simulated user input,
  request input, raw URL input, or other test inputs in `route(...)`.
- Only use `route(...)` in specs when the spec tests `route(...)`
  itself, or when the wrapped value is part of the code under test
  rather than user-provided input.
- For dedicated frontend icons, add image files under `public/images`
  and point at the `/images/...` path instead of pasting new inline SVG
  path blobs into components.
- Keep shared Sass split into focused partials under `src/public/assets`
  instead of building one giant stylesheet file.
- In Sass entry aggregators, load the general container and layout
  partials before child-component partials, and load the responsive
  override partials last.
- Prefer lowering a general selector's specificity, for example with
  `:where(...)`, over adding stronger selectors just to fight stylesheet
  order.

## Core

- If a file from the old logic holds only shared helper
  functions, put that code in the `src/public/features` folder, in a
  `*-helpers.ts` file. (Overrides the general `src/features` rule
  for files under `src/public/`.)
- Bundle entry files now live directly in `src/public`, not in a nested
  `src/frontend/public` folder.
- Treat `src/frontend` as the backend-facing Nest integration layer for
  `src/public` runtime.
- Leave no browser globals behind.
- Do not add global functions, global variables, or
  `window`-attached runtime helpers.
- Keep frontend runtime code under `src/public`.
- Put frontend styles and similar assets in `src/public/assets`.
- Keep shared Sass entry files as thin aggregators and move the real
  component or layout styles into focused partials in
  `src/public/assets`.
- Order Sass `@use` rules so the general layout, surface, and form
  partials come before child-component partials such as tag, tree, and
  role styles, and keep responsive cross-component overrides last.
- Put page-level and workflow-level code in `src/public/features`.
- Put service classes and API/runtime utilities in
  `src/public/services`.
- Keep entities and shared type models under `src/public/entities` or
  at the `src/public` root, not mixed into bundle files.

## Folder Expectations

- Put reusable UI pieces in `src/public/components`.
- Put dialog components in `src/public/components/dialogs`.

## Naming Rules

- Prefer `RoleView` for read-only role displays and `TagField` for the
  shared tag-input component.
- Avoid wordy method names that repeat the owning class name.
  Example: in a dialog class, prefer `onRenderActions()` over
  `renderDialogActions()`.
- If a child-class method is meant to be called by a parent class, name
  it with an `on` prefix.
- If that parent-called callback returns HTML or `ReactNode`, prefer an
  `onRender...` or `onBuild...` prefix.
- If that parent-called callback returns plain data, strings, class
  names, booleans, or other non-HTML values, prefer `onGet...`.
- Treat that `onGet...` rule as covering every non-HTML return type,
  including labels, booleans, ids, numbers, route fragments, class
  names, and config objects.
- Do not use `onRead...`, `onBuild...`, or `onRender...` for those
  non-HTML return values.
- Rename existing non-HTML callbacks to `onGet...` when you touch the
  file they live in, instead of adding new mixed naming next to them.
- Do not use `onBuild...` for raw strings such as CSS class names.

## Components

- Any component longer than 20 lines, not counting import lines, should
  be written in React class style.
- If a page still needs hooks to start up, use a very small
  function wrapper and move the real UI body into a class component.
- Shared dialog behavior should live in a common base dialog class, and
  the real dialogs should inherit from it.
- Reusable custom form fields and interaction widgets should live in
  their own component files, even when they are small.
- Prefer reusable class-style components for custom fields instead of
  dialog-local or page-local render helpers.
- For Stack Overflow style tag inputs, keep tags and text input inline in
  one field, commit on Space or Enter, restore the last editable tag on
  Backspace, and do not let random field clicks clear the current tags.
- When such a tag field offers suggestions, selecting a suggestion must
  commit the tag immediately and clear the editable text.
- Keep extra tag-field controls such as dropdown and gear buttons
  inside the field chrome, not as separate buttons next to it.
- Keep each component's props class in the same file as that component.
- Do not place component prop models in `public-types.ts`.
- For component props and component state, prefer classes over raw
  `type` or `interface` aliases.
- Keep defaults in one place only.
- Prefer prop or state class field initializers, or state-class
  constructors, over repeating the same default in `static defaultProps`,
  destructuring fallbacks, and initial state objects.
- Trust the component prop or state class once that default is there; do
  not declare the same default again elsewhere in the component.
- In class components, prefer `const p = this.props;` over destructuring
  every prop out of `this.props`, and prefer `p.*` over repeated
  `this.props.*` reads inside the same method.

## Testing

- Every component and helper should have a `.spec.ts` file.
- Specs should test real behavior, not just that a file exists,
  type-only trivia, or source text.
- Prefer one shared compiler-backed requirement suite that parses the
  frontend TypeScript sources once and reuses that parsed tree across
  many rule checks, instead of adding lots of duplicate source-scan
  specs.
- Use `dummyDomReact` from `dom-dummy-react.ts` for UI behavior tests.
- Prefer the `ReactDom` instance API: `render()`, `bindGlobals()`,
  `flushTwice()`, `restoreGlobals()`, and `swapGlobal()`.
- Prefer interaction-driven tests: render, click, type, submit, and
  check what the user can see.
- Avoid junk placeholder tests that only pad coverage.
- Wrap React-render-driven test flows correctly with the existing dummy
  DOM helpers so `act(...)` warnings do not appear.

## Refactor Guidance

- Keep public bundle entrypoints compatible while you move
  implementation details out of `public`.

## Documentation

- For parent-called callbacks that already get their shared contract
  meaning from a base class, keep subclass and implementation doc
  comments focused on why that one component returns the value or
  what its override changes.
- Document every new code path and every changed existing logic path
  with short comments or TSDoc where the behavior is not already
  obvious.
- For enforced frontend runtime files, keep every checked class, field,
  and method covered by a real doc comment.
- Use the shared compiler-backed requirement suite to fail builds when a
  checked doc comment is missing or when `AccountManager.get()` is cached
  into a variable, field, or direct instance-typed prop.
- When you edit docs here, reflow the changed paragraphs and bullets so
  no line goes past 80 characters.

## Review Checklist

Before you finish frontend work, check:

- Bundle entry files live directly in `src/public`.
- Dialogs live under `src/public/components/dialogs`.
- Long components use class style.
- Each changed component or helper has a real `.spec.ts`.
- Tests use the dummy DOM React helpers for behavior where appropriate.
- UI typecheck and relevant Jest specs pass.

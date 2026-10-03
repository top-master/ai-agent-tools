# Platform: android

Stack-specific addenda for Android / Java / Kotlin / Gradle projects.
Load this file in addition to `../AGENTS.md` whenever a consumer's
root `AGENTS.md` declares `platform: android`. Everything below is
*added to* the generic rules — nothing here is meant to *replace* a
generic rule.

## Project context

This file is loaded by Android clients of the xkalq VPN product.
The PHP backend lives at `/Users/jon/projects/xkalq-web` (a Laravel
app). The mobile client talks to it for authentication, the pricing
endpoint, the `verify-google-billing` endpoint, and the Google Play
RTDN webhook. When a task touches the auth flow, billing
verification, obfuscated id encoding, or anything else where the
client and server share a contract, read the matching code in that
repo before editing here, and adjust both sides together when the
contract changes.

## Scope — Android test fixtures

The generic Scope rule on test fixtures suggests
"`README.md`, `<build-config>`" as sample paths. In this stack, the
build-config name is `build.gradle`. Use that.

## Testing & diagnostics — Gradle / JUnit

- Run unit tests with `./gradlew test`, and instrumentation tests
  with `./gradlew :testCoverage`. For a single module, prefix the
  task with the module name (for example `./gradlew :app:test`).
- A clean test run prints no unclaimed warnings or log lines. When a
  code path under test emits diagnostics (logger output, `Log.w`,
  deferred stderr, retry banners, etc.), the test must assert on what
  was emitted — not silence it. Capture the log boundary, record the
  calls, and write an `assertEquals(...)` (or
  `assertThat(...).matches(...)`) against the full captured text. A
  bare no-op stub with no follow-up assertion is forbidden: it hides
  regressions where the message text drifts or a new line appears. If
  the message is genuinely uninteresting, ask whether the production
  code should be emitting it at all before reaching for a silent stub.
- When a single test class has many cases that all exercise the same
  noisy path, factor the spy setup into a small `captureXxx()` helper
  next to the tests and reuse it — but each test still owns its own
  `assert...` against the captured output. Shared helpers reduce
  boilerplate; they do not replace per-test assertions.

## Core rules — helper file convention

When a file from the old logic only contains shared helper functions,
place that code in the project's `features` folder, in a
`*Helpers.java` or `*Helpers.kt` file.

## Core rules — library-type drift

Never paper over a Git-dependency's or library's types with a local
compatibility shim — no local stubs that re-declare fields, no
ambient type augmentation, and no local casts that exist only to
add a member the upstream contract should already expose. Those
shims silently mask upstream drift, so a stale or half-built
dependency starts looking healthy and the real fix gets deferred
indefinitely. If the compiler reports a member as missing on a type
that demonstrably exists in the dependency's source, treat that as
a signal that the dependency's compiled output (AAR/JAR) is out of
date or the checkout has drifted from the source you are reading —
fix the build pipeline or the checkout, do not hide the symptom.
The same rule applies to runtime values: do not re-implement,
polyfill, or shadow members that the upstream library owns.

## Documentation — doc-comment placement above modifiers

Don't misplace doc comments and/or comments, for example, they
should NOT be after modifiers, like `final`, `private`, `public`,
`@Override`, or any other Java/Kotlin annotation or modifier.

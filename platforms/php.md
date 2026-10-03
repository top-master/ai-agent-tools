# Platform: php

Base rules for any PHP project. A more specific PHP stack (for example
`laravel`) loads this file first and then layers its own rules on top as
overrides. Everything here applies to every PHP consumer unless a more
specific platform file overrides it.

## A PHPDoc type is documentation, not a runtime guarantee

PHP does not enforce a PHPDoc `@param`, `@var`, or `@return` at run time.
A caller can pass a value the annotation forbids, and the code still runs
with that value. So the annotation guides the reader and the IDE; it does
not promise the type actually holds at run time.

- A runtime check that a static analyzer (phpstan, psalm, an IDE
  inspection) reports as "always true", "already narrowed", "dead", or
  otherwise redundant only because it trusts a PHPDoc MUST stay. The
  annotation may be wrong at run time; the check is what catches it. Do
  not delete the check, and do not delete the PHPDoc it rests on, to make
  the analyzer pass.
- When the analyzer blocks on such a case, silence the analyzer for that
  one spot (an ignore entry scoped to it) and keep both the check and the
  doc. Suppressing the tool is the right move here; deleting real guards
  to please it is not.
- `@var` documentation blocks fall under the same rule. One may
  intentionally state a type that is not a subtype of what the analyzer
  infers, to document a value's real shape for the reader; keep it and
  suppress the analyzer rather than stripping the doc.
- Carve-out: a NATIVE type declaration is different, because PHP DOES
  enforce it at run time. A typed parameter (`string $x`), a return type
  (`: Foo`), and a typed property (`private int $n`) cannot hold another
  type, so a guard the native type makes redundant is genuinely dead and
  may be removed. This rule is only about a type that lives in a PHPDoc.

## Teardown, a finally-block, and a destructor are three different things

These name three distinct cleanup mechanisms with different scope and
timing. Do not use one term for another in prose, comments, or docs; say
exactly which one runs the cleanup you mean.

- A `try`/`finally` block runs its `finally` the moment control leaves
  the enclosing `try` -- whether by normal fall-through, `return`, or a
  thrown exception -- inside the SAME function scope. It is lexical and
  deterministic: cleanup that must pair with work started in that block
  belongs here.
- A teardown is a TEST-framework lifecycle hook (PHPUnit `tearDown()` /
  `tearDownAfterClass()`), a SEPARATE method the framework calls after the
  test method has already returned. It is not a language construct and is
  not tied to any one `try` block; it runs even when no exception was
  thrown, and only under the test runner.
- A destructor (`__destruct()`) is called by PHP when the object's last
  reference goes away or at script shutdown. Its timing is refcount/GC
  driven, NOT lexically scoped, so it is the weakest guarantee of the
  three -- never rely on it for prompt or ordered cleanup.

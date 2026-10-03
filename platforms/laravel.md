# Platform: laravel

Stack-specific addenda for PHP / Laravel / Composer projects. Load
this file in addition to `../AGENTS.md` whenever a consumer's root
`AGENTS.md` declares `platform: laravel`. Everything below is
*added to* the generic rules; nothing here is meant to *replace* a
generic rule.

## Load `php.md` first; treat these rules as overrides on top of it

Laravel is a PHP stack, so the base PHP rules apply here too. Before using
anything below, load and follow `~/AGENT-tools/platforms/php.md`. Then
treat every rule in this file as a layer on top of those: where a rule
here conflicts with a `php.md` rule, the one here wins; everywhere else,
both apply.

## Composer runs pass `--ignore-platform-req=php`; never edit the PHP pin

Some Laravel repos here keep an old PHP pin in `composer.json` (for
example `"php": "^7.4"`) on purpose, while the host machine runs a
newer PHP (8.x). The code is kept compatible with both; the pin
records the oldest PHP the project still supports, and production
may still run it. A plain `composer install` on the newer host then
refuses with "your php version does not satisfy that requirement",
which is a false alarm, not a real conflict.

- Pass `--ignore-platform-req=php` on every Composer command that
  resolves and/or installs packages (`install`, `update`,
  `require`, `remove`) in such a repo. That flag skips only the PHP
  version check and keeps every other platform check (`ext-*`,
  `lib-*`) active.
- When the installed Composer is too old to know
  `--ignore-platform-req=<name>`, fall back to the broad
  `--ignore-platform-reqs` flag.
- Never "fix" the refusal by raising the `php` pin in
  `composer.json`, and never lower the host's PHP to match. The pin
  is a support statement owned by the operator; changing it is a
  breaking change to the package's contract, not an install fix.
- A repo whose pin already matches the host (for example
  `"php": "^8.3"` on a PHP 8.5 host) needs no flag; only add it
  where Composer actually refuses on the PHP version.

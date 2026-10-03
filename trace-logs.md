# Trace-logs: helping a future reader follow the code

Sometimes when something goes wrong, we open the log and try to
follow what happened. If the code stays quiet at the moments that
matter, we cannot tell which path the program took, and we have
to guess. Trace-logs are small messages we add to the code so
that the log later tells the whole story by itself, with no
guessing.

## What a good trace-log says

Each line should answer two simple questions: **what just
happened** and **why**. Examples (short, written like you would
say them out loud):

- "purchase: started for plan-id 7 (recurring=true, isBlocking=true)."
- "purchase: rejected — a previous blocking-purchase is yet in progress."
- "Flow: skipped — request is no longer pending (request-code: 12)."
- "onPurchasesUpdated: ITEM_ALREADY_OWNED → triggering syncExistingPurchases to restore it."
- "checkGooglePayReady: already connected → returning true."

Notice the shape:

1. A short prefix that names the place we are in — usually the
   method name, sometimes a section name like `Flow:` or
   `Client:`. The prefix lets a reader grep for one place's log
   lines without seeing every other place too.
2. A small verb or phrase that says what happened: `started`,
   `rejected`, `skipped`, `triggering`, `returning`.
3. The **reason** or the **piece of state** that made us go this
   way: which id, which code, which flag, which error.

You do not need full sentences. Short, plain phrases are
better than long ones.

## Where to put a trace-log

Add one whenever **the code chooses a path** and the choice
matters for understanding later:

- At the very start of a method that does real work (so the
  reader knows we entered, and with what input).
- At every `if` / `else` / `switch` arm whose decision is not
  obvious from the next line. Say which arm was taken and why.
- Right before a silent `return` that skips work. The reader
  must know the work was skipped, not forgotten.
- Right before something that takes time (a network call, a
  query) so the reader can see the wait if it gets stuck.
- After something finishes, but only when the result is more
  than "no exception was thrown" — e.g. `code=X`, `success`,
  `chose offer with 1 pricing-phase`.

You do **not** need a log on small wrappers, getters, or
helper methods that just compute and return — those don't
change behavior.

## When *not* to add a log (avoid double-logging)

If the next method we call already prints a clear log with the
same scope, do not add another one right before it. Two lines
about the same step just clutter the log and slow the read.

Good shape — only one of these is needed, not both:

- `caller`: "verify: server said OK → calling finalize."
- `finalize`: "finalize: started — plan-id 7 is recurring."

The `finalize` line by itself tells the reader everything the
`caller` line would have. Keep the `finalize` line. Drop the
`caller` line.

### Special case: the callee already says "started"

This is the strongest form of the rule, and it comes up a lot:
when the very next method that runs already says its own
"started" line (for example `acknowledge: started.` or
`consume: started.`), the caller must NOT add a "starting" line
of its own — not even one that carries extra context like
"we chose acknowledge because the plan is recurring." The
callee's own first line runs on the very next breath and names
the same scope; the caller would just be telling the reader the
same thing twice in a row.

In that case the caller's only logs left are FAILURE-side ones —
the paths the callee never reaches:

- "finalize: failed since client disconnected." — the callee
  never starts on this path, so this is the only place the
  reader can learn that the call did not happen and why.
- "finalize: skipped — request is no longer pending." — same
  shape: the callee never sees this path either.

If the caller has no failure path of its own and the callee
already logs "started" with the same scope, the caller logs
nothing at all. That is fine — silence is correct when the next
line already tells the whole story.

This rule applies to thin **dispatchers** too: a method whose
only job is to pick between two helpers that BOTH log "started"
themselves drops its own "starting" line as well. Let the chosen
helper's `started.` carry the whole story; the reader sees which
helper was picked from the helper's name in the next line.

### Mark the silence — leave a `// Note: ...` comment

When you decide to leave a path unlogged because the next method
already logs the same scope, leave a one-line `// Note: ...`
comment right where the log would have gone. The comment names
which method already logs it. Without the note, a future reader
(or a future you) sees silent code and assumes you forgot — and
adds a log that duplicates the downstream one. Silence without a
note looks the same as a missing log; the note is what tells the
two apart.

Shape — short, one line, no story. The method name MUST sit
inside back-ticks so a reader can tell the symbol apart from the
surrounding prose:

    // Note: already logged by `myMethod`.

A note that drops the back-ticks is a bug; fix it the moment you
see one.

Concrete uses (real call sites):

    // Note: already logged by `launchBillingFlow`.
    launchBillingFlow(props, productDetailsList.get(0));

    // Note: already logged by `verifyOnServer`.
    verifyOnServer(purchase, props);

    // Note: already logged by `acknowledgePurchase` and `consumePurchase`.
    if (planResult.isRecurring()) {
        acknowledgePurchase(client, purchase, props, planResult);
    } else {
        consumePurchase(client, purchase, props, planResult);
    }

Two carve-outs from the one-liner shape (back-ticks still
required on every method name):

- **If-else dispatcher** — when one note covers a whole if-else
  because both arms delegate to a helper that logs the same way,
  the note must name BOTH helpers (as in the third example
  above). If the two arms call into helpers that don't log the
  same way, drop back to one note per arm so each arm is
  self-explanatory.
- **Silent dispatcher in the chain** — when the immediate
  downstream method itself stays silent on success and the
  reader-visible log comes from a method one step further down,
  name the further-downstream methods and call out the silent
  middle:

      // Note: already logged by `acknowledgePurchase` and `consumePurchase`
      // (`finalizePurchase` is a silent dispatcher).
      finalizePurchase(purchase, props, planResult);

Rule of thumb: when the called method's first log already
mentions the same scope (request-code, product-id, plan-id) and
says "started" / "received" / "handling", that is enough. Add a
caller-side log only when one of these is true:

- The callee is generic or shared with many places and its log
  would not name the specific scope on its own.
- The caller has a failure path the callee never reaches (the
  failure-side lines above).

## A small picture, end to end

When the user taps Buy, a clean log should read like a story:

    purchase: started for plan-id 7 (recurring=true, isBlocking=true).
    purchase: querying Google for product details: prod.monthly
    Flow: Launching Billing Flow for request: 5
    Flow: attached subscription offer-token for request: 5
    onPurchasesUpdated: received code=0, purchases=1, isInitialSync=false.
    processPurchase: PURCHASED, token=…  (or the next step)
    Verifying purchase on server: GPA…
    acknowledge: started.
    acknowledge: successful.
    Finishing request: 5.

If a step goes wrong, exactly one line should tell us where and
why. No extra lines, no missing lines.

## How to check your work

After you add logs, picture a teammate who has never seen this
code reading **only** the log for one purchase. Ask:

1. Can they tell which path the code took at each `if`?
2. Can they tell *why* a request was skipped or rejected?
3. Is the same fact printed more than once on the same path? If
   yes, drop the duplicate (see "avoid double-logging" above).

If all three answers are good, the trace-logs are doing their
job.

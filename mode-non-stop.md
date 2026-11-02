# The `be non-stop` run mode

The `be non-stop` keyword in a prompt turns on this mode for the whole
task; `continue non-stop` (and `continue nonstop`) are aliases that turn it
on the same way -- use one to turn the mode on again after it ended (see "The
mode lasts until the task ends"). The word is only the trigger; these are the
rules the run follows.
It builds on the `non-stop` mode: read `~/AGENT-tools/non-stop.md` and follow
every rule in it (its "finish first, ask last" rules and the rest); this file
only adds the decision-logging on top of them.

## The mode lasts until the task ends, across every prompt that resumes it

Once on, the mode holds for the rest of the task, across turns, until the user
turns it off or gives a new, unrelated task. A prompt that only resumes the
running work keeps the mode on, without the keyword:

- a prompt that a tool hands in for the user, such as the job report that
  `memory-watcher.sh` types in through `launch.sh`, or a background-task
  notification;
- the user's answer to a question of the run, or a status check.

## Decide on your own, and log every automatic decision in HTML

Make every choice the task needs by yourself, the way the `non-stop` mode
already says, and instead of pausing to ask, write each decision you made
on your own into an HTML report. That report is the record the user reads
afterward in place of the questions the run held back.

- Pick the most reasonable option for each open choice, act on it, and
  record it. A choice the user could reasonably want a say in still gets
  decided in the run, not asked; the log is where they see it and can push
  back later.
- Every run under this mode adds a new decisions section to the report and
  keeps all previous sections in place. Read the existing report first,
  then put a new section at the top (newest first) so the older sections
  stay listed below it. A first run starts the report with one section.
- Each section carries a short label (a timestamp and/or a one-line task
  name) and lists that run's decisions, one per row: what was chosen, the
  options that were weighed, and the reason.
- Build the report as a self-contained HTML file (styles inline, no
  external requests) and hand it to the user rendered. Put it where the
  project keeps scratch output (a `./todo/` folder when one exists), else a
  session-temp path, and keep the same path for the whole session so the
  sections gather in one file.
- Only a genuine hard blocker still stops the run early, exactly as the
  `non-stop` mode defines it; log the blocker and everything done around it
  rather than trading the whole task for a question.

# Making old and new framework versions both work

This is a rule file for AI agents. When you are sent here, read all of it and
do what it says. The words are kept simple on purpose, but every detail still
matters, so do not skip any line.

## First, remember why you were sent here

The main rule file sends you here when the person's message has any of these
words in it:

- `be compat`
- `be compatability` (yes, even spelled that way)
- `extends`

Write down in your head which of these words showed up. You need it in two
places later: the picture-test rule and the naming rule.

## Rule 1: Never take a feature away

If the code already uses a feature (for example, a card theme on a screen),
keep that feature. Do not delete it just because an older version of the
framework does not have it built in. Your job is to make it keep working on
both the old and the new version, not to drop it.

## Rule 2: Add a small class that builds on the real one

To make a newer property work on an older framework, write a small new class.

- The class extends (builds on top of) the component that the framework
  already has.
- The new class adds the missing property so the rest of the code can use it
  the same way on both versions.

## Rule 3: Do not talk about versions or "compatibility" in the code

While you add this support, keep the reason hidden in the code:

- Do NOT write any framework version number anywhere (no names or numbers of a
  version).
- Do NOT write "for compatibility", "workaround", "shim", or anything that
  explains it is there to bridge versions.
- The only hint you are allowed to leave is the short word `Compat` placed at
  the END of the class name, like a tag at the tail of the name (for example,
  `SomethingCompat`).

## Rule 4: When to add the `Compat` tag, and when not to

Now use the word you remembered at the top (the word that sent you here):

- If the ONLY word was `extends`: do NOT put the `Compat` tag on the class
  name. You still follow the rest of Rule 3 (no version, no compatibility
  talk).
- If any `be ...` word was there (`be compat` or `be compatability`), even if
  `extends` was there too: DO put the `Compat` tag on the class name.

In short: a `be ...` reason means keep the `Compat` tag; only-`extends` means
drop the `Compat` tag but keep every other part of the naming rule.

## Rule 5: The picture test (a snapshot `.png` test)

This rule makes a test that saves a picture of the thing as a `.png` file (this
is called a snapshot or golden test). It builds the thing on screen, saves the
picture, and later runs check the new picture matches the saved one. That
proves the look did not change: the "before" picture and the "after" picture
are the same, and if someone breaks it later, the pictures stop matching and
the test fails.

But this rule does NOT always run. Two filters decide it:

- Filter 1 (what it covers): only make the picture test for UI parts, the
  things a person can see on screen (a card, a button, a whole screen). Do NOT
  make a picture test for non-visual code such as data classes, services, math
  helpers, or network code.
- Filter 2 (why you are here): only make the picture test if a `be ...` phrase
  (`be compat` or `be compatability`) is the reason you were sent to this file.
  If the ONLY reason was `extends`, skip the picture test.

Run the picture test only when BOTH filters pass. Otherwise skip it.

### The picture test may need a tool installed first

Saving and comparing `.png` pictures may need a testing tool or package. First
check whether that tool is already installed and ready in the project.

- If it is already there and ready: just use it.
- If it is NOT there: tell the user what would need to be installed. In that
  message include the good points (pros), the bad points (cons), which choice
  most people pick, and why. Then:
  - If installing it is a big or heavy change (large download, touches many
    files, slows the build): tell the user BEFORE you install anything and let
    them choose.
  - If installing it is small and light: you may install it and then tell the
    user what you added, still with the pros, cons, popular choice, and why.

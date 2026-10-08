# Doxygen: link forms in doc-comments

A platform file whose `Lang-rules:` line names `doxygen` loads this file. Its
rules govern how a doc-comment (`/*! ... */`, `/** ... */`, `///`) names a
symbol, to make Doxygen turn the name into a link. They refine "In a
doc-comment, leave a name the doc generator links bare" in `comment.md`: that
rule says when a name stays bare, and these rules say which form makes Doxygen
link it.

## Link a macro with `#NAME`

Doxygen links a macro only when the doc-comment writes it as `#<NAME>`, which
leads to that macro's own doc-comment. A bare macro name, or one in backticks,
gets no link.

- Write `#MAX_RETRIES`, `#ENABLE_TRACING` or `#LOG_LEVEL`, not `MAX_RETRIES`
  or `` `MAX_RETRIES` ``.
- A function-like macro takes the same form, without its parentheses: write
  `#MAKE_HANDLE`, not `MAKE_HANDLE()`.
- A macro used inside a code snippet (`#if ENABLE_TRACING`) stays in its
  backticks, since the snippet is code, not a name.

## Keep an operator name in backticks

Doxygen may not link an operator member such as `operator()()` or
`operator->()`, and its text then shows up mangled or plain. Keep every
operator name in backticks, where it reads as code.

## Shorten a repeated class name with `@ref <Class>::<member> "<member>()"`

Once a doc-comment has named the class it talks about, spelling that class out
again in front of each of its members only repeats it. Link the member with
`@ref`, and give the link the short text the reader sees:

    @ref Widget::data "data()"

- The link still leads to the member's own documentation, while the text reads
  `data()` alone.
- Use this when the class is already plain from the text around it. Where it is
  not, write the whole name, such as `Widget::data()`, which Doxygen links
  as is.

## Link a function with `@ref <name>` when its parameters do not matter

`@ref` lets the name stand alone: write `@ref parseHeader`, without the `()`
and without the signature. The reader then sees no empty parentheses, which
would read as a call with no arguments.

- Use it only when the parameters do not matter for what the comment says, or
  when the function has several overloads and every one of them does what the
  comment documents.
- When one overload is meant, name that overload with its parameter types, such
  as `@ref parseHeader(const QByteArray &)`.

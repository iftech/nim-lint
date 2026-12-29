.. title:: Stock Checks

.. importdoc:: writing_checks.md
.. importdoc:: api/lint/private/config
.. importdoc:: api/lint/checks

Lint ships with some universal project-agnostic checks.

To use them, import them in your [config](config.html). Each check lives in its own module, so you can import only the ones you need:

.. code-block:: nim

  import lint
  import lint/checks/header
  import lint/checks/globals

Or import every stock check at once:

.. code-block:: nim

  import lint
  import lint/checks

Both forms expose the same check values and settings types. Importing a single module keeps the config's namespace small and makes it obvious which checks the project uses; importing `lint/checks` is shorter when you use most of them.

# header

The [let header] check validates that the source files start with a configured string.

Use it to enforce a common file header, such as a copyright or license notice.

## Config sample

The test config declares:

.. include:: ../tests/fixtures/example/linter.nim
  :code:
  :start-after: #ANCHOR: headerCheck
  :end-before: #ANCHOR_END: headerCheck

This is an ordinary `check`, not a `semCheck`, so it does not require `--semantic`.

## Fixture example

This file starts with the configured header and produces no findings:

.. include:: ../tests/checks/fixtures/header/configured.nim
  :code:

This file does not start with the configured header, so it produces a finding at line 1, column 0:

.. include:: ../tests/checks/fixtures/header/missing.nim
  :code:

## Settings

| Setting      | Type     | Default                         | Description                                                                                                                               |
| ------------ | -------- | ------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------- |
| `header`     | `string` | `""`                            | The exact prefix expected at the start of the file. An empty string accepts every file.                                                   |
| `findingMsg` | `string` | `"Missing or incorrect header."` | The message reported when the prefix does not match. Override it to describe your project's header policy, or omit it to use the default. |

## Matching behavior

- The check compares the configured `header` with the beginning of the source verbatim, after normalizing CRLF (`\r\n`) line endings to LF (`\n`) in both strings.
- The comparison is a prefix check, not a line check. Include a trailing newline in `header` when the next line must follow the complete header; otherwise a file with additional characters on the same first line still matches.
- A mismatch produces one finding at line 1, column 0.
- The runner applies the usual `#nolint` suppression and requested line ranges.

# patterns

The [let patterns] check reports source text that matches a forbidden regular expression, unless an allowed expression matches the entire forbidden match.

Use it for simple textual rules, such as banning particular calls. This is an ordinary `check` and does not require `--semantic`.

## Config sample

The test config declares:

.. include:: ../tests/fixtures/example/linter.nim
  :code:
  :start-after: #ANCHOR: patternsCheck
  :end-before: #ANCHOR_END: patternsCheck

Patterns use the syntax supported by the `regex` package. Use Nim raw string literals (`r"..."`) so backslashes reach the regex compiler unchanged.

## Fixture example

.. include:: ../tests/checks/fixtures/patterns/example.nim
  :code:

With the sample config, the allowed expressions permit `PeerId.random()`, `PeerId.random(42)`, and `PeerId.random(-7)`, while `PeerId.random(seed)`, `PeerId.random(42 + 1)`, both `.withTimeout` calls, and the call inside the string literal are reported. Commented lines are skipped unless `includeComments` is true.

## Settings

| Setting           | Type          | Default                                       | Description                                                                                                                                                            |
| ----------------- | ------------- | --------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `forbidden`       | `seq[string]` | `@[]`                                         | Patterns to search for. Each match produces a finding unless an allowed pattern exempts it.                                                                            |
| `allowed`         | `seq[string]` | `@[]`                                         | Exceptions matched against the entire text of each forbidden match, not against the surrounding line. An empty list means no exceptions.                               |
| `includeComments` | `bool`        | `false`                                       | If `true`, commented lines are included in the pattern checks.                                                                                                         |
| `findingMsg`      | `string`      | `$forbiddenMatch` matches `$forbiddenPattern` | Message template. `$forbiddenMatch` is replaced with the matched text and `$forbiddenPattern` with the original forbidden pattern. Use `$$` for a literal dollar sign. |

## Matching behavior

- Source is searched one line at a time; patterns cannot match across line breaks. Anchors such as `^` and `$` apply to each line.
- Unless `includeComments` is `true`, commented lines are skipped.
- Each forbidden pattern is searched independently, so one line can produce findings from more than one pattern or from several matches of the same pattern.
- An allowed expression exempts only the current forbidden match. Matching some other text on the line does not suppress a finding.
- Findings point to the start of the match. The runner applies the usual `#nolint` suppression and requested line ranges.

.. important::
  `includeComments` affects only lines that have `#` as the first non-space character (including doc comments that start with `##`), i.e. the simplest form of [Nim comments](https://nim-lang.org/docs/manual.html#lexical-analysis-comments).

  Multiline comments (`#[...]#`) and legacy comments (`discard """..."""`) are not checked and may still produce false positives.

  Luckily, this simplest form of comments is also the most widely used one.

# globals

The [let globals] check reports declarations at module scope, where they become state shared by every routine in the file.

Global variables are inputs to functions that their signatures do not show. They complicate testing, hide dependencies, and make code harder to read. Prefer passing state explicitly, or grouping it in a type.

## Config sample

The test config declares:

.. include:: ../tests/fixtures/example/linter.nim
  :code:
  :start-after: #ANCHOR: globalsCheck
  :end-before: #ANCHOR_END: globalsCheck

This is an ordinary `check`, not a `semCheck`, so it does not require `--semantic`.

## Fixture example

.. include:: ../tests/checks/fixtures/globals/example.nim
  :code:

The sample config forbids all three categories, so every module-scope declaration in the fixture is reported, including declarations inside both branches of a module-scope `when`. Declarations inside the routine and template bodies are accepted.

## Settings

| Setting      | Type                       | Default                                        | Description                                                                                       |
| ------------ | -------------------------- | ---------------------------------------------- | ------------------------------------------------------------------------------------------------- |
| `forbidden`  | `set[ForbiddenCategory]`   | `{vars}`                                       | Which kinds of module-scope declarations to report.                                               |
| `findingMsg` | `string`                   | `$forbiddenDeclaration` is declared at module scope. Avoid global variables as they introduce implicit dependencies that are not visible in function signatures, complicate testing, reduce readability, increase code complexity, and hinder reusability by coupling functions to external state. | Message template. `$forbiddenDeclaration` is replaced with the declared name. |

`ForbiddenCategory` has three values: `vars`, `lets`, and `consts`. Combine them freely: `{vars, lets}` forbids mutable and immutable module-scope values but permits constants, and `{}` disables the check.

## Reported declarations

- `var` declarations, including `threadvar` and exported `var*` names.
- `let` and `const` declarations, when the corresponding category is in `forbidden`.
- Declarations inside a module-scope `when` branch, since they are still module-scope names. Both branches are inspected, not just the branch Nim would select.

Declarations inside routines are not reported: locals in `proc`, `func`, `method`, `iterator`, `converter`, `template`, and `macro` bodies are invisible to the check. Neither are `type` declarations, imports, or exports.

Each declared name produces its own finding, so `var a, b: int` reports both `a` and `b`. Findings point at the name, and the runner applies the usual `#nolint` suppression and requested line ranges. To keep a justified global, put `#nolint` on the line that declares it.

# todo

The `todo` check requires TODO line comments to reference an issue number immediately after the marker. Tracking follow-up work in an issue keeps it discoverable outside the source file.

## Config sample

The test config declares:

.. include:: ../tests/fixtures/example/linter.nim
  :code:
  :start-after: #ANCHOR: todoCheck
  :end-before: #ANCHOR_END: todoCheck

This ordinary check does not require `--semantic`.

## Fixture example

.. include:: ../tests/checks/fixtures/todo/example.nim
  :code:

The fixture covers accepted separators and spacing, missing or malformed issue numbers, trailing comments, ignored prose and block-comment openings, and a string literal that still looks like a TODO comment in raw source.

## Settings

| Setting | Type | Default | Description |
| ------- | ---- | ------- | ----------- |
| `findingMsg` | `string` | TODO comment must reference an issue (e.g. TODO:1234). An issue reference keeps follow-up work traceable. | Message for a TODO without an issue number. |

## Matching behavior

- `TODO` must be the first non-whitespace text after `#` or the documentation-comment prefix `##`. Matching is case-insensitive, so `Todo`, `todo`, and `toDO` also count.
- Accepted forms include `# TODO:1234`, `# TODO 1234`, and `# todo#1234`. TODO must be followed by a space, `#`, or `:`. Spaces or tabs may follow the separator; the number must consist of decimal digits, without an identifier suffix. A description may follow the number.
- A missing separator or issue number produces a finding. An issue mentioned later in the description does not satisfy the rule.
- Words such as `todolist` and comments such as `# explain TODO` are ignored.
- Matching uses regular expressions on each raw source line, starting at its first `#`. Trailing comments are checked too. Block-comment openings (`#[` and `##[`) do not match. There is no syntax tracking: strings containing `# TODO` and `# TODO` lines inside block comments can produce findings.
- Findings point to the TODO marker. The runner applies the usual `#nolint` suppression and requested line ranges.

# result

The `result` check disallows uses of Nim's implicitly declared `result` variable in value-returning routines. Prefer an expression-based return or an explicit `return`. Routines that never use `result` satisfy the rule; declaring a variable named `result` is not required.

This check derives from the [Status Nim Style Guide's `result` return rule](https://status-im.github.io/nim-style-guide/language.result.html).

## Config sample

The test config declares:

.. include:: ../tests/fixtures/example/linter.nim
  :code:
  :start-after: #ANCHOR: resultCheck
  :end-before: #ANCHOR_END: resultCheck

This ordinary AST-based check does not require `--semantic`.

## Fixture example

.. include:: ../tests/checks/fixtures/result.nim
  :code:

The explicit declaration and its assignment are accepted. Each of the later routine kinds produces a finding for its implicit `result` use.

## Settings

| Setting | Type | Default | Description |
| ------- | ---- | ------- | ----------- |
| `findingMsg` | `string` | Do not use implicit `result`. Prefer an expression-based return or an explicit `return`. See the Status Nim Style Guide: https://status-im.github.io/nim-style-guide/language.result.html | Message for each implicit use. |

## Matching behavior

- Reports each read or write of `result` in a `proc`, `func`, `method`, `converter`, macro, or anonymous value-returning routine.
- An explicit `var`, `let`, or `const` declaration of `result` permits subsequent uses in that scope. Its initializer is checked before the binding takes effect. Loop variables and routine parameters named `result` are explicit bindings too.
- Nested routines are checked independently, including inside routines that declare their own `result`.
- Field names (`value.result`), constructor fields, named arguments, comments, and strings are not implicit variable uses. Table keys and values are expressions and are checked.
- Templates, iterators, and routines without a return type or with literal return type `void` have no implicit result of their own and are skipped.
- The check uses syntax rather than symbol resolution or macro expansion. Findings point to each use; the runner applies the usual `#nolint` suppression and requested line ranges.

# silentExceptions

The [let silentExceptions] check reports exceptions silenced by `discard` statements in `except` branches. Silent handlers hide unexpected failures and make debugging harder; unexpected exceptions should fail loudly, while expected exceptions should be handled deliberately with `expect`.

## Config sample

The test config declares:

.. include:: ../tests/fixtures/example/linter.nim
  :code:
  :start-after: #ANCHOR: silentExceptionsCheck
  :end-before: #ANCHOR_END: silentExceptionsCheck

This ordinary AST-based check does not require `--semantic`.

## Fixture example

.. include:: ../tests/checks/fixtures/silentExceptions.nim
  :code:

The three direct discards in `except` branches are reported. Assertive raising, re-raising, handled exceptions, `finally` blocks, and a `discard` nested inside another statement are accepted.

## Settings

| Setting | Type | Default | Description |
| ------- | ---- | ------- | ----------- |
| `findingMsg` | `string` | Do not silence exceptions with `discard`. For unexpected exceptions, raise assertively: `except SomeError as e: raiseAssert "Unexpected exception: " & e.msg`. For expected exceptions, use `expect`. | Message for a silenced exception. |

## Matching behavior

- Reports each direct `discard` statement, including `discard value`, in the body of an `except` branch.
- Reports bare `except:` handlers as well as handlers with exception types and `as` bindings.
- Does not report `discard` in `finally` blocks, re-raises, `raiseAssert`, or other handled exception paths.
- Checks syntax rather than resolved exception types or macro expansions. `discard` nested inside another statement in the handler, such as `if condition: discard`, is not reported.
- Findings point to the `discard` statement. The runner applies the usual `#nolint` suppression and requested line ranges.

# chronicles

Checks for [Chronicles](https://github.com/status-im/nim-chronicles) structured logging are grouped by domain in `lint/checks/chronicles/{messages,fields,payloads,bounds}`. Import `lint/checks/chronicles` explicitly and use `chronicles.messages`, `chronicles.fields`, `chronicles.payloads`, and `chronicles.bounds`. Each domain module exports its checks and settings types. The check modules do not import the Chronicles package.

Selective imports such as `from lint/checks/chronicles import messages` also work. Keep `fields` qualified as `chronicles.fields` to avoid its collision with Nim's built-in `fields` iterator.

Chronicles checks with multiple diagnostics expose descriptively named message settings, documented below. The single-diagnostic `payloads` check uses `findingMsg`. Message templates accept named placeholders; `$$` produces a literal dollar sign.

`messages`, `fields`, and `payloads` are ordinary checks over parsed source. They recognize unqualified `trace`, `debug`, `info`, `notice`, `warn`, `error`, and `fatal` calls in command or parenthesized form, including inside routines. They do not resolve whether a same-named call belongs to Chronicles. Fields may be named (`peer = value`), backtick-quoted names, string selectors, or bare identifiers. Findings point to the message or field value; the runner applies line selection and `#nolint` suppression.

## messages

`chronicles.messages` checks literal message punctuation and sentence counts after trimming whitespace. Nonliteral messages are ignored.

### Config sample

.. include:: ../tests/fixtures/example/linter.nim
  :code:
  :start-after: #ANCHOR: chroniclesMessagesCheck
  :end-before: #ANCHOR_END: chroniclesMessagesCheck

### Fixture example

.. include:: ../tests/checks/fixtures/messages/example.nim
  :code:

With default settings, the punctuation example, two-sentence example, question-mark example, and six-sentence example all produce findings. With the example config, trailing `.` and up to five sentences are accepted, so only the `?` punctuation and six-sentence examples are reported. The fixture comments call out both cases.

### Settings

`MessagesSettings` provides:

| Setting | Type | Default | Description |
| ------- | ---- | ------- | ----------- |
| `allowedTrailingPunctuation` | `set[char]` | `{}` | Sentence-ending characters allowed at the end of a message. The empty default disallows trailing punctuation. |
| `sentencePunctuation` | `set[char]` | `{'.', '!', '?'}` | Recognized sentence punctuation. A character followed by whitespace starts another sentence, independently of the trailing-punctuation policy. |
| `maxSentences` | `Positive` | `1` | Maximum accepted sentence count. Empty messages are accepted. |
| `punctuationFindingMsg` | `string` | Log message must not end with this punctuation. | Literal message for disallowed trailing punctuation. |
| `sentenceFindingMsg` | `string` | Log message must contain no more than $maxSentences sentences. Keep the event concise; move additional explanation to a hint field or pass details through other log fields. | Sentence-limit message template. `$maxSentences` expands to the configured limit. |

### Matching behavior

- Only literal string messages are checked; computed message expressions are ignored.
- The message is trimmed of surrounding whitespace before both checks. An empty message is accepted.
- A trailing-punctuation finding is produced when the last character is in `sentencePunctuation` and not in `allowedTrailingPunctuation`.
- Sentence counting starts at 1 for a non-empty message and increments for each character in `sentencePunctuation` that is followed by whitespace. The final character is not a sentence separator, and trailing-punctuation acceptance does not affect the count.
- Both policies can report on the same message, producing two findings at the message literal.
- Findings point to the message literal. The runner applies line selection and `#nolint` suppression.

## fields

`chronicles.fields` checks named and bare field names and exception-text conventions.

### Config sample

.. include:: ../tests/fixtures/example/linter.nim
  :code:
  :start-after: #ANCHOR: chroniclesFieldsCheck
  :end-before: #ANCHOR_END: chroniclesFieldsCheck

### Fixture example

.. include:: ../tests/checks/fixtures/fields/example.nim
  :code:

With default settings, `id`, `x`, and the bare `x` are short and reported. The example config adds `id` and `ip` to `exceptions`, so `id` is accepted, while `x` and the bare `x` remain findings. The `message` field is reported because it is configured as an exception-text alias and its value comes from `getCurrentExceptionMsg()`.

### Settings

`FieldsSettings` provides:

| Setting | Type | Default | Description |
| ------- | ---- | ------- | ----------- |
| `minLength` | `int` | `3` | Minimum accepted field-name length. |
| `exceptions` | `seq[string]` | `@[]` | Names exempt from the minimum length. Configure project-specific exceptions such as `id` and `ip` explicitly. |
| `exceptionField` | `string` | `"err"` | Recommended exception-text field. |
| `exceptionAliases` | `seq[string]` | `@[]` | Aliases to report when their value is exception text (`exc.msg` or `getCurrentExceptionMsg()`). Configure aliases to enable this policy; the example uses `description`, `error`, `message`, and `msg`. |
| `nameLengthFindingMsg` | `string` | The $kind '$field' is too short (needs to be at least $minLength characters long). | Name-length message template. `$kind` is `field` or `bare field`, `$field` is the field name, and `$minLength` is the configured minimum. |
| `exceptionFindingMsg` | `string` | ``Use `$exceptionField` for exception text instead of `$field`.`` | Exception-field message template. `$exceptionField` is the recommended exception-text field and `$field` is the reported alias. |

### Matching behavior

- Named fields and bare field names are checked against `minLength`; names listed in `exceptions` are exempt. The finding message distinguishes `field` from `bare field`.
- Exception-alias findings are enabled only for field names in `exceptionAliases` whose value is a `.msg` selection or a `getCurrentExceptionMsg()` call. The check does not require exception text to use `exceptionField`; it reports configured aliases when their value matches exception text.
- A field can produce both a name-length finding and an exception-alias finding if both policies apply.
- Findings point to the field value. The runner applies line selection and `#nolint` suppression.

## payloads

`chronicles.payloads` reports configured payload fields at payload-free log levels, regardless of whether their values are bounded or formatted. It checks field names and levels over parsed source; [bounds](#bounds) independently checks logged-value representations through semantic analysis.

### Config sample

.. include:: ../tests/fixtures/example/linter.nim
  :code:
  :start-after: #ANCHOR: chroniclesPayloadsCheck
  :end-before: #ANCHOR_END: chroniclesPayloadsCheck

### Fixture example

.. include:: ../tests/checks/fixtures/payloads/example.nim
  :code:

The only finding is `data` at the `warn` level. `payloads` checks field names and levels, not the value's type or representation. The same field at `debug` and `info` is accepted because those levels are not payload-free, and `count` is not an elevated field.

### Settings

`PayloadsSettings` exposes the settings below. Configure `elevatedFields` explicitly to enable the policy: field names are project-specific. The example uses `payload`, `data`, `rpcMsg`, `certificate`, and `ticket`. Emptying either list disables the policy.

| Setting | Type | Default | Description |
| ------- | ---- | ------- | ----------- |
| `payloadFreeLevels` | `seq[string]` | `@["warn", "error"]` | Log levels that must stay payload-free. |
| `elevatedFields` | `seq[string]` | `@[]` | Field names treated as payloads. Configure these explicitly to enable the policy. |
| `findingMsg` | `string` | ``Log level `$level` must not contain payload field `$field`.`` | Message template. `$level` and `$field` expand to the log level and payload field name. |

### Matching behavior

- The check compares log call levels against `payloadFreeLevels` and field names against `elevatedFields` using exact names.
- It does not inspect the field value's type or representation; any value of a configured field name is reported. If `elevatedFields` or `payloadFreeLevels` is empty, nothing is reported.
- Findings point to the field value. The runner applies line selection and `#nolint` suppression.

## bounds

`chronicles.bounds` is a semantic check (see [Semantic checks]), requiring `semCheck` and `--semantic`. It examines values passed to Chronicles outputs after macro and `formatIt` expansion, across all field names. Basic scalar types, strings, enums, tuples of bounded values, and bounded `results.Opt` values are accepted. Other values need a formatter, a configured outer bounding call, or a trusted type name. A call buried inside a larger unbounded expression does not exempt the whole expression.

### Config sample

.. include:: ../tests/fixtures/example/linter.nim
  :code:
  :start-after: #ANCHOR: chroniclesBoundsCheck
  :end-before: #ANCHOR_END: chroniclesBoundsCheck

### Fixture example

.. include:: ../tests/checks/fixtures/bounds.nim
  :code:

With default settings, the unbounded `Raw` payload and the sequence, array, and aliased sequence of `Raw` are reported. `Formatted` is accepted because it has a `formatIt` implementation; `@[1.byte].len` is accepted because `len` is a configured bounding call; and the scalar count is accepted.

### Settings

`BoundsSettings` provides:

| Setting | Type | Default | Description |
| ------- | ---- | ------- | ----------- |
| `boundingCalls` | `seq[string]` | `@["len"]` | Trusted outer calls that bound a value, matched by unqualified name. Configure project-specific helpers explicitly; nested calls do not exempt the surrounding expression. |
| `ignoredTypes` | `seq[string]` | `@[]` | Trusted type names, either simple names such as `Duration` or module-qualified names such as `times.Duration`. Qualified names avoid trusting unrelated types with the same name. |
| `valueFindingMsg` | `string` | ``Potentially unbounded log field `$field` of type `$type`: implement `chronicles.formatIt` for this type.`` | Message template for values other than sequences and arrays. `$field` and `$type` expand to the field name and resolved value type. |
| `collectionFindingMsg` | `string` | ``Potentially unbounded log field `$field` of type `$type`: implement `chronicles.formatIt` for this collection type or log its `.len`.`` | Message template for sequences and arrays, including aliases. Accepts `$field` and `$type`. Other types with custom `len` operations use `valueFindingMsg`. |

### Matching behavior

- Accepted values include basic scalar types, strings, enums, tuples whose elements are all bounded, and bounded `results.Opt` values. Collections (sequences and arrays) are reported with `collectionFindingMsg` unless their elements are bounded, a formatter exists, an outer bounding call wraps the value, or the type is trusted.
- Only the outer expression can bound a value: `len(x)` is safe, but `(len(x), x)` and `x & y.len` still contain the raw payload.
- A `formatIt` implementation is responsible for producing an appropriate representation.
- The semantic check supports directly written calls with literal messages and named/bare fields, using Chronicles textline/textblock outputs. Disabled logs, uninstantiated generics, and JSON output (which expands away `setProperty`) cannot be checked.
- Type-specific `formatIt` declarations in the import closure count even when the formatter preserves the input type; this fallback is not a visibility or overload-resolution check. The rule checks representation policy, not whether a formatter actually redacts sensitive data.
- Findings point to the original field value in the checked source. The runner applies line selection and `#nolint` suppression.

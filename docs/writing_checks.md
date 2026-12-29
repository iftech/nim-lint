.. title:: Writing Custom Checks
.. importdoc:: api/lint/private/types

Custom checks are ordinary [Check] or semantic [SemCheck] values exported by Nim modules. Like any other Nim module, a check module can sit next to the config that uses it in your project or be installed with Nimble.

# Using an LLM agent

Lint ships an authoring skill at `.agents/skills/writing-lint-checks/` in its [source repository](https://github.com/iftech/nim-lint/tree/develop/.agents/skills/writing-lint-checks). Copy the entire directory, including `references/`, from the Lint release your project uses into the same location in your project:

```text
.agents/
  skills/
    writing-lint-checks/
      SKILL.md
      references/
        ordinary-check.md
        semantic-check.md
```

Agents with skill discovery can load it when you ask them to write or extend a Lint check. For agents without discovery, explicitly provide `SKILL.md` and let the agent read the relevant reference file. For example:

```text
Use .agents/skills/writing-lint-checks/SKILL.md to implement a Lint rule
that flags trailing whitespace. Prefer an ordinary check unless resolved
symbols or types are necessary. Add it to our existing lint config and
compile the config and try the linter on our existing sources. Do not add
tests unless asked.
```

The skill helps clarify the policy, choose ordinary or semantic inputs, implement against the project's API version, and smoke-check the compiled executable on existing sources. It does not add test suites or fixtures unless requested; testing custom rule logic is the project's choice. It is guidance, not an executable generator or a guarantee that generated code is correct. Review the rule and observed output before adopting it. Update the copied skill when upgrading Lint.

# A minimal check module

This is an example module from the tests:

.. include:: ../tests/fixtures/example/linters/namelinter.nim
  :code:
  :hide-lines-starting-with: #ANCHOR

A check module contains:

- a settings type, which may be empty
- a proc taking the original source text, the file's AST, and the settings, returning a sequence of [Finding]
- one [Check] per rule, created with [initCheck]

For example, `let varNames* = initCheck(runVarNames)` constructs a check; use
`initCheck(runVarNames, VarNamesSettings(minLength: 4))` to supply explicit defaults.
`Linter` and all `addCheck` overloads remain supported for compatibility,
but new code should use `initCheck`.

Checks receive the original source as a `string` and the parsed file as a `PNode` from Nim's own compiler AST module (`compiler/ast`). Lint neither converts the tree nor provides a tree type of its own: the node a check walks is exactly the node the parser produced.

A check can inspect the source text, match on AST nodes, or combine both. It doesn't modify its inputs: the source and AST are shared by every step that runs against the file.

The old `proc(ast: PNode, settings: S): seq[Finding]` registration remains available but is deprecated. Add `source: string` as the first parameter to migrate; checks that only inspect the AST can leave it unused.

.. important::
  To make `compiler/ast` importable in your check module and the Lint config, you have to add the Nim compiler source path to the compiler config:

  .. include:: ../tests/fixtures/example/linter.nims
    :code:
    :hide-lines-starting-with: #ANCHOR

  Put that in a [config file](https://nim-lang.org/docs/nimc.html#compiler-usage-configuration-files) affecting your check module and Lint config, e.g. `linter.nims` for `linter.nim`.

## Checking comments

The original source preserves comments, whitespace, and line endings. This example checks standalone comment lines for TODO markers:

.. include:: ../tests/fixtures/example/linters/commentlinter.nim
  :code:
  :hide-lines-starting-with: #ANCHOR

## Semantic checks

A semantic check receives a separate typed AST in addition to the original source and parsed AST. Its callback has the signature `proc(source: string, ast, typed: PNode, settings: S): seq[Finding]`, where `S` is the check's settings type.

Construct it with [initCheck], just like an ordinary check. The callback's extra `typed` parameter selects the overload returning a [SemCheck]. The config declares it with `semCheck` rather than `check`; using the wrong declaration is a compile error. Settings and defaults work the same way for both.

This example requires an explicit, type-specific `$` proc or func for every non-generic object or distinct type declared at module level. It compares resolved parameter types rather than names. Standard or user-defined generic fallbacks do not satisfy the rule. The example deliberately searches only declarations in the checked module; it does not perform overload resolution or verify the safety of the formatter's body.

.. include:: ../tests/fixtures/example/linters/stringifylinter.nim
  :code:
  :hide-lines-starting-with: #ANCHOR

The parsed and typed trees both use `PNode`, but they are separate inputs. Semantic analysis resolves identifiers into symbols and can expand or transform code; it does not preserve every syntactic distinction. A semantic check can still consult the parsed tree or original source when it needs those distinctions.

.. warning::
  Semantic checks also run on partial trees after compiler errors. Nodes can have missing types, error types, or incomplete children. Check the information needed by a rule before using it, and do not infer a result from unavailable information. Nodes originating in imported macros or templates can refer to another file; findings refer only to the file being checked.

Semantic checks run only with `--semantic`. See [the CLI guide](./cli.html#semantic-checks) for the matching Nim installation requirement, compiler configuration, and analysis limitations.

## Settings

Settings are a plain object. Give the fields a default value in the type definition.

.. include:: ../tests/fixtures/example/linters/namelinter.nim
  :code:
  :start-after: #ANCHOR: settings
  :end-before: #ANCHOR_END: settings

A config that provides settings has its keys checked against this type, so a misspelled key is a compile error.

## Findings

A [Finding] carries a position and a message, and nothing else.

A check does not know the file it runs against, the step it belongs to, or the severity its findings are reported with. The runner attaches all of that when it collects findings, which is what lets the same check run at different severities in different steps.

For findings in source text, construct a [Finding] with a 1-based line, a 0-based column, and a message, as in the comment check above.

Use [toFinding] to build one from an AST node; it extracts the position from the node:

.. include:: ../tests/fixtures/example/linters/namelinter.nim
  :code:
  :start-after:#ANCHOR: runConstNames
  :end-before:#ANCHOR_END: runConstNames

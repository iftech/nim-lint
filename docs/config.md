.. title:: Config File

.. importdoc:: api/lint/private/config

The config file is a Nim program. It imports Lint, imports the linters you want, and calls [runLint] with a block describing the run:

.. include:: ../tests/fixtures/example/linter.nim
  :code:
  :hide-lines-starting-with: #ANCHOR

Compiling this file produces your lint executable.

.. important::
  To make `compiler/ast` importable in your linter and the Lint config, you have to add the Nim compiler source path to the compiler config:

  .. include:: ../tests/fixtures/example/linter.nims
    :code:
    :hide-lines-starting-with: #ANCHOR

  Put that in a [config file](https://nim-lang.org/docs/nimc.html#compiler-usage-configuration-files) affecting your linter and Lint config, e.g. `linter.nims` for `linter.nim`.

# Global config

The top of the block configures global settings for the run:

.. include:: ../tests/fixtures/example/linter.nim
  :code:
  :start-after: #ANCHOR: globalConfig
  :end-before: #ANCHOR_END: globalConfig

`sources` defines the scope of `.nim` files this config can lint. Each entry is either a path to a file, a path to a directory, or a glob pattern. Command-line targets select a subset of this scope; files outside it are skipped, even when explicitly targeted.

.. note::
  Paths are resolved relative to the current working directory, so run the executable from your project root.

`ignoredPatterns` lists glob patterns for files to skip everywhere, including explicit command-line targets. `*` matches within a path segment, `**` crosses segments, and `?` matches one character.

.. important::
  Patterns are always written in UNIX form, with `/` as the separator, even on Windows: `src/generated/**/*`, never `src\generated\**\*`.

# Step config

A `step` selects checks from the imported linters. Steps run in declaration order. Ordinary checks receive the original source and parsed AST; semantic checks additionally receive the typed AST.

.. include:: ../tests/fixtures/example/linter.nim
  :code:
  :start-after: #ANCHOR: stepConfig
  :end-before: #ANCHOR_END: stepConfig

The label in quotes is a human-readable of the step in the report.

A step may declare its own `ignoredPatterns`. Those are added to the top-level ones for that step only, so you can run a linter everywhere except a directory without excluding that directory from every other linter.

The same linter can be used by more than one step, for example to run the same checks strictly on production code and leniently on tests.

# Checks

A `check` selects an ordinary rule from a linter. For example, the step "Check naming" above uses `varNames` and `constNames`. A `semCheck` selects a semantic rule that also reads the typed AST. Both declarations accept the same settings and severity fields.

The example config also imports a linter requiring custom string representations and declares:

```nim
step "Check string representations":
  semCheck customDollar:
    severity = error
```

Ordinary and semantic checks can share a step and run in declaration order. The declaration matches the rule's registered interface: using `check` for a semantic rule, or `semCheck` for an ordinary rule, is a compile error.

A check section specifies how to report its findings.

`severity` is either `hint` or `error`:

- **hints** are informational. A run with only hints still succeeds.
- **errors** fail the run.

`settings` is optional. When present, its keys are checked against the settings type the check declares, so a misspelled key is a compile error. When absent, the check's own defaults apply.

Semantic checks are disabled unless the executable is run with `--semantic` (or `-s`). Without that flag, ordinary checks still run and a warning names the configured semantic checks that were skipped. Declaring `semCheck` does not implicitly enable expensive analysis. See [the CLI guide](./cli.html#semantic-checks).

# Programmatic evaluation

Use `lintConfig` instead of `runLint` to build the same typed configuration
without reading command-line arguments or starting a run. Import `lint/evaluation`
to evaluate it without console output, report files, or process termination:

.. code-block:: nim

  import lint
  import lint/checks/globals
  import lint/evaluation

  let config = lintConfig:
    sources = ["src"]
    step "Globals":
      check globals:
        severity = error

  let outcome = evaluate(config)
  for file in outcome.report.fileReports:
    for step in file.stepReports:
      for finding in step.findings:
        discard finding.finding.line

`RunResult` includes attributed findings, run counts, elapsed time, typed events,
`exitMode`, and `complete`. A check exception returns an incomplete result with
previously completed files preserved. Parse failures are recorded and later files
are still checked. Source-read failures retain the existing per-file parse-error
behavior; discovery errors and consumer callback exceptions propagate. Optional `targets` narrow the
configured sources; `semantic = true` enables semantic checks. Semantic analysis
still executes Nim compile-time code and is not a sandbox.

An optional GC-safe `onEvent` callback receives notifications immediately, so
consumers can stream completed file reports and diagnostics before the run ends.
The CLI uses this same evaluator; formatting and `quit` live in its adapter.

# Check modules

Lint ships with some stock checks that you enable by importing them and adding them in your config. Import `lint/checks` for all of them, or a single module such as `lint/checks/header` for just one. See [Stock Checks](./stock_checks.html) for the available checks and their settings.

You can also import custom check modules from your repository or from a Nimble package. The repository's `tests/fixtures/example/linters/namelinter.nim` is an example to start from. See [Writing Custom Checks](./writing_checks.html) for the details.

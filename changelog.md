# Changelog

- `[!]`—backward incompatible change
- `[+]`—new feature
- `[f]`—bugfix
- `[r]`—refactoring
- `[t]`—test suite improvement
- `[d]`—docs improvement

## WIP

- `[+]` Stock checks: Add `silentExceptions` to report `discard` statements in `except` blocks.
- `[+]` Skill: Add instruction on how to write tests for new checks.
- `[+]` Skill: Require fixtures to serve as documentation and define check-agnostic and check-specific test and fixture layouts.
- `[d]` Docs: Add fixture examples with findings, settings references, and behavior notes to the stock checks guide.
- `[t][r]` Rewrite tests around committed fixtures and public evaluation, remove `checksupport`, and separate check-specific tests from framework tests.

## 1.3.6 (December 24, 2026)

- `[!][+]` Stock checks: patterns: Commented lines are skipped by default. To return the old behavior, `includeComments` setting has been added.

## 1.3.5 (December 23, 2026)

- `[+]` Stock checks: Add explicitly imported Chronicles logging checks, grouped into messages, fields, payloads, and semantic bounds validation.
- `[+]` GitHub Action: Delete stale inline finding comments after complete runs, preserve comments for current findings and leave them unchanged after incomplete runs.
- `[+]` Stock checks: result: Add a link to the Status Style Guide to the default finding message.

## 1.3.4 (December 16, 2026)

- `[+]` Stock checks: Add `result` to disallow uses of Nim's implicitly declared result variable.

## 1.3.3 (December 15, 2026)

- `[+]` Stock checks: Add `todo` to require issue numbers in TODO line comments using line-by-line regular expressions.

## 1.3.2 (December 11, 2026)

- `[+]` Add `initCheck` constructors for ordinary and semantic checks. Deprecate the empty `Linter` type and `addCheck` while retaining compatible adapters.
- `[+]` Stock checks: Add `globals` check that reports module-scope declarations, configurable through `forbidden` to forbid `vars`, `lets`, `consts`, or any combination. Defaults to `{vars}`.
- `[f]` Resolve same-named check values when individual check imports shadow them with module names, so `import lint/checks/header` works with `check header:`.
- `[r]` Stock checks: Move each check into its own module under `src/lint/checks/`, keeping `lint/checks` as the single import that registers them and re-exports their settings types.
- `[r]` Separate typed evaluation (`lint/evaluation`) and configuration construction (`lintConfig`) from CLI formatting, report writing, and process termination. Preserve incremental reporting and existing CLI behavior.
- `[t][r]` Replace broad CLI-output tests with smaller typed stock-check, configuration, evaluation, and semantic-analysis tests. Keep a minimal interface smoke test and isolated compiler-termination coverage; remove obsolete failure fixtures.

## 1.3.1 (December 10, 2026)

- `[!]` GitHub Action: Default to linting changed lines with `scope: diff`; use `scope: files` for the previous whole-changed-file behavior, or `scope: all` to check all configured sources. Map PR-head line ranges into the integrated checkout.
- `[+]` GitHub Action: Add `summary-comment` (default `true`) to toggle summary creation and updates independently of inline finding comments; disabling it leaves existing summaries unchanged.
- `[+]` GitHub Action: Note when findings fall outside the PR diff, linking to changed files when annotations are enabled or to run logs otherwise.
- `[f]` Include deletion boundaries in diff scope, so removing a required header or emptying a file still runs checks and reports findings at the affected surviving lines.
- `[r]` Use Nim's human-readable `Duration` formatting in logs and PR summaries, rounded to the nearest millisecond, or `<1 millisecond` for durations shorter than one millisecond. Add human-readable `elapsed` to JSONL summaries alongside whole-millisecond `elapsedMs` totals.
- `[r]` GitHub Action: Make finding comments more compact, with severity and check-name badges on one line, no step heading, and the original message Markdown preserved.
- `[r]` GitHub Action: Show only nonzero hint/error totals as badges, or a green `lint: no findings` badge when there are no findings, with run statistics in a table inside collapsed details. Keep partial-run warnings visible and omit exit-code and unconditional footer text.
- `[r]` Omit zero hint/error counts from per-file and total stdout summaries; print `no findings` in the total summary when both counts are zero.
- `[r]` Replace internal `strformat` interpolation with `strutils.%` and add a repository lint rule against `&` and `fmt` interpolation.
- `[t]` Cover compact comment formatting, outside-diff links, and configurable action scopes, including renames, deletion-only diffs, and line mapping into synthetic merge checkouts.

## 1.3.0 (December 9, 2026)

- `[!]` Replace `--format` / `-f` with additive `--github-annotations`; human-readable output is always printed. GitHub Action annotations are opt-in through the `github-annotations` input (default `false`).
- `[+]` Show per-file elapsed time and total run time, measured with a monotonic clock. Include total milliseconds in JSONL reports and PR summaries.
- `[+]` Report per-file `OK`, finding counts, or `INCOMPLETE`, followed by overall totals. Color terminal statuses unless `NO_COLOR` is set or `TERM=dumb`.
- `[+]` Include files checked, checks run, checks skipped, and incomplete files in the human-readable summary, using the same counters as the JSONL report.
- `[+]` Add `--report:PATH` for versioned JSONL finding records and a final summary with check counts and incomplete-file totals, preserving completed file findings after a check crashes. Expose the report path as a GitHub Action output.
- `[+]` GitHub Action: Create resolvable PR review threads on eligible diff lines, deduplicate against existing threads (including resolved ones), and update one summary comment. Commenting is best-effort with `pull-requests: write`; lint failures still fail the run.
- `[f]` Print and flush completed file reports immediately so a later crashing check does not discard earlier results.
- `[f]` Escape GitHub annotation messages and properties correctly and use one-based annotation positions.
- `[f]` Include Lint's source in the action's executable cache key and fail if a successful linter invocation produces no report, preventing stale CLI binaries from silently skipping checks.
- `[f]` Return exit code 1 for invalid CLI options or a missing report path; explicit help still exits successfully.
- `[r]` Show fully ignored files only in targeted or verbose runs; show ignored steps only with `--verbose`.
- `[t]` Separate failure fixtures from default test sources and cover reporting, annotations, and crash-output preservation.

## 1.2.1 (December 4, 2026)

- `[+]` Stock checks: Add `patterns` checks.
- `[f]` Stock checks: Header: Fix Windows compatibility.

## 1.2.0 (December 3, 2026)

- `[!]` Targeted linter runs (e.g. `./linter path/to/target`) now respect config and step level `ignoredPatterns`.
- `[!]` Targeted linter runs (e.g. `./linter path/to/target`) now respect config `sources`, i.e. you can't lint what's not in the sources.
- `[+]` Ship header check with Lint.
- `[f]` Targeted run on glob pattern would include non .nim files. Now only .nim files are linted in all targeted run cases: file, directory, and glob.
- `[f]` Fixed line ranges on Windows.

## 1.1.1 (November 25, 2026)

- `[+]` Expose `LINT_ROOT` to the GitHub Action's setup command and default to `nimble setup --requires:"file://$LINT_ROOT" -y`, resolving the exact action checkout alongside project dependencies without a duplicate version pin or global project installation.
- `[+]` Add `--verbose` / `-v` for real-time per-file analysis and checking progress. Semantic progress is now opt-in; warnings and errors remain visible by default.
- `[f]` Preserve Windows drive-letter paths when parsing CLI targets instead of truncating them at the drive colon.

## 1.1.0 (November 23, 2026)

- `[+]` Set up project dependencies in the GitHub Action when semantic checks are enabled. Override the `setup` command or set it to empty to skip.
- `[+]` Ship a portable `writing-lint-checks` agent skill with ordinary/semantic selection guidance and verified examples.
- `[+]` Add semantic checks registered with `addCheck` and declared with `semCheck`. Pass `--semantic` or `-s` to analyze resolved symbols and types alongside the original source and parsed AST.
- `[+]` Report compiler diagnostics as warnings and run semantic checks on available partial trees. Each file uses its own compiler configuration and import closure; JavaScript analysis is unsupported.
- `[+]` Pass original source text to checks alongside the parsed AST. AST-only `addCheck` registration remains supported but is deprecated; add `source: string` as the check proc's first parameter.
- `[f]` Resolve `$nim` and installation configuration from Nim on `PATH` during semantic analysis, rather than from the linter executable's location.
- `[f]` Flush semantic analysis errors as they arrive and identify each analysis target, preserving diagnostic context when the compiler terminates directly.
- `[f]` Select GitHub Action PR targets from the PR head instead of the synthetic merge, excluding unrelated newer base-branch changes.
- `[f]` Enable compiler stdlib VM callbacks for semantic analysis without requiring users to define `nimcore`. Report compiler errors while omitting compiler warnings and hints.
- `[f]` Catch non-`CatchableError` exceptions in checks.
- `[t]` Use Lint to lint Lint.
- `[t]` CI: Use nimbus-common-workflow.
- `[d]` Add an LLM skill to generate linters.

## 1.0.0 (November 9, 2026)

- 🎉 initial release.

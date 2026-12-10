.. title:: CLI

Compile the config and run the executable:

```shell
nim c -d:release linter.nim
./linter
```

The output you get looks like this:

```
src/clean.nim    OK (1 millisecond)
src/foo.nim    hints: 1, errors: 1 (2 milliseconds)
[Check naming][varNames][hint][src/foo.nim:7:2] variable `ok` is shorter than 3 characters
[Check naming][constNames][error][src/foo.nim:4:2] constant `answer` should start with `k`
---
hints: 1, errors: 1
files checked: 2, checks run: 4, checks skipped: 0, incomplete files: 0
total time: 4 milliseconds
```

Elapsed times use a monotonic clock and are rounded to the nearest millisecond for display with Nim's built-in `Duration` formatting, such as `1 second and 42 milliseconds`. Durations shorter than one millisecond are displayed as `<1 millisecond`. Per-file time covers parsing, semantic analysis, and checks; total time also includes discovery and reporting up to the final summary.

Each file's summary and findings are printed and flushed as soon as checking that file finishes, so completed results remain visible if a later check crashes. Overall totals are printed only when the run finishes. Each file has a summary followed by its findings. Finding lines carry the step label, check name, severity, position, and message. `OK` means no findings remain after suppression and requested line filtering. If enabled semantic checks cannot run because no typed tree is available, the summary says `INCOMPLETE` (or appends `(INCOMPLETE)` to its counts), not `OK`. Analysis warnings still need attention even when a partial tree is available. Per-file and total finding counts omit zero hints and errors. When neither has findings, the total summary prints `no findings`. The final summary after `---` totals all findings and always includes files checked, checks run, checks skipped, and incomplete files, including zero values for those statistics. These are the same counters as in the structured report: checks count per-file invocations, not distinct configured checks. Skipped checks include ignores, parse failures, and disabled or unavailable semantic checks; incomplete files are those whose enabled semantic checks lacked a typed tree.

## Structured JSONL reports

Pass `--report:PATH` to write a JSON Lines report in addition to the readable output (and any requested GitHub annotations):

```shell
./linter --report:lint-report.jsonl src/foo.nim
```

The parent directory must already exist. The destination is truncated at the start of each run, then appended to as files finish. Report write failures fail the command rather than silently dropping the report.

Each physical line is a JSON object with `schemaVersion: 1` and an explicit `type`. Finding records are written and flushed after each completed file; a single summary record is written last:

```json
{"type":"finding","schemaVersion":1,"file":"src/foo.nim","step":"Naming","check":"constNames","severity":"error","line":7,"column":3,"message":"Expected prefix k"}
{"type":"summary","schemaVersion":1,"complete":true,"exitCode":1,"hints":0,"errors":1,"filesChecked":1,"incompleteFiles":0,"checksRun":2,"checksSkipped":0,"elapsedMs":4,"elapsed":"4 milliseconds"}
```

Finding records contain `file`, `step`, `check`, `severity` (`hint` or `error`), `line`, `column`, and `message`. Positions are one-based, with unavailable positions represented as 1. File paths are as selected by the runner, relative to the runtime working directory unless an absolute target was used. Messages contain the original text, encoded as JSON strings (including escaped newlines). Findings respect suppression, ignores, and requested line ranges, just like readable output.

Summary fields:

- `complete`: whether the runner reached its normal end, including a handled parse failure or no matching sources. This does not imply success or availability of all semantic checks.
- `exitCode`: the linter exit code.
- `elapsedMs`: total elapsed run time in whole milliseconds, including time before a handled crash.
- `elapsed`: the same duration rounded to the nearest millisecond for display in CLI and PR summaries, or `<1 millisecond` when shorter than one millisecond.
- `hints`, `errors`: finding totals for completed files; their sum is the number of finding records.
- `filesChecked`: files with completed reports, including parse failures and files without findings. Ignored and outside-sources files are excluded.
- `incompleteFiles`: completed files whose enabled semantic checks could not run because no typed tree was available.
- `checksRun`: check invocations started, including a crashing invocation. Each check counts separately for each file, even if suppression or line filtering hides all its findings.
- `checksSkipped`: check invocations skipped for selected in-scope files because of global/step ignores, parse failures, disabled semantic checks, or an unavailable typed tree. Files outside `sources` are excluded. Checks not reached after a crash are not counted.

A crashing check writes a summary with `complete: false` and `exitCode: 4`; findings from the crashing file are not included. If termination bypasses error handling, there is no summary. An empty file or missing final summary therefore means interruption, not success. Consumers must validate each record's schema version and type, require exactly one summary as the final record, and must not interpret a partial report as a successful run. A report may be absent or contain a truncated line if the process cannot start or writing is interrupted. Compiler diagnostics and progress remain on stderr, not in this report.

## Colored output

On a terminal, `OK` is green and `INCOMPLETE` is yellow. Output redirected to a file or pipe stays plain. These environment variables disable color:

- `NO_COLOR`: color is disabled whenever this variable is set, even to an empty value.
- `TERM`: color is disabled when its value is `dumb`.

Neither variable forces color on when output is redirected.

## Exit codes

The exit code tells you what happened:

| Exit code | Meaning                                                                                  |
| --------- | ---------------------------------------------------------------------------------------- |
| 0         | No errors. Hints may still have been reported.                                           |
| 1         | At least one finding was reported as an error, or a CLI option was invalid.                                           |
| 2         | A source file could not be parsed.                                                       |
| 3         | Nothing to lint: no file matched the config's `sources` or the arguments.               |
| 4         | A check raised an exception. This is a bug in the check, not in your code.               |

# Run options

With no arguments, the executable lints the config's `sources`:

```shell
./linter
```

## Verbose progress

Pass `--verbose` (or `-v`) to report per-file progress in real time:

```shell
./linter -v foo.nim       # Checking: foo.nim
./linter -s -v foo.nim    # Semantic analysis: foo.nim, then Checking: foo.nim
```

Progress messages go to stderr and are flushed immediately. Semantic analysis is reported only for files with applicable semantic checks. Without `-v`, neither progress message is printed. Findings, summaries, skipped-check warnings, and analysis errors are unaffected by verbosity.

## Semantic checks

Pass `--semantic` (or `-s`) to run semantic checks in addition to ordinary checks:

```shell
nim --version                      # verify this is the project's Nim version
nim c -d:release linter.nim
./linter --semantic
```

.. important::
  Compile `linter.nim` with the Nim version your project uses, and keep that same Nim installation on `PATH` when running `./linter --semantic`. Recompile `linter.nim` whenever you change the project's Nim version.

The lint executable embeds the compiler front end it was built with, while semantic analysis reads standard-library sources from disk. Changing the Nim on `PATH` does not switch the executable's embedded compiler. For example, if your project uses Nim 2.2.12 but `linter.nim` was compiled with Nim 2.4.0, select Nim 2.2.12 and recompile `linter.nim` before running semantic checks.

Without `--semantic`, ordinary checks still run and Lint warns about configured semantic checks that were skipped.

.. tip::
  Semantic checks can be much slower than ordinary checks. To reserve them for manual runs on selected targets, omit `--semantic` from normal runs and use `./linter -s path/to/source` when needed. Explicit targets still respect global and step-level ignore patterns. Semantic analysis runs only when a file has applicable semantic checks.

Each file with applicable semantic checks is analyzed as an entry point, including its recursive imports. The compiler loads the applicable Nim configuration files; Lint does not infer arguments supplied only by a Nimble task or custom build command. Analysis uses an independent compiler context per selected file, so overlapping dependencies can be analyzed again.

.. warning::
  Semantic analysis evaluates configuration scripts, macros, and compile-time code. Run it only on code you trust. It is more expensive than ordinary checking and is not sandboxed.

Compiler errors are reported as analysis warnings, with locations when available. Compiler warnings and hints are not printed; they are not lint findings. Semantic checks still run on partial typed trees after recoverable errors. If no tree is available, Lint names the checks that could not run and continues with ordinary checks and other files. These warnings alone do not fail the run; error findings and check exceptions retain the exit codes above. With `--verbose`, each analyzed target is identified by a `Semantic analysis: <file>` marker on stderr. Compiler errors are reported immediately and flushed, so diagnostics already received remain visible if analysis terminates directly. Some fatal compiler failures can terminate the process before recovery.

Line ranges and `#nolint` filter check findings, not compiler diagnostics or notices about unavailable analysis. JavaScript semantic analysis is not supported; a JS-configured file produces a warning and its semantic checks do not run.

## Linting a subset

Arguments narrow `sources` and respect global and step-level `ignoredPatterns`. A target cannot expand the configured scope: files outside `sources` are reported on stdout as `Skipped: <file> (outside configured sources)` and are not parsed or checked. A run containing only skipped files succeeds with no findings. Files ignored globally or by every step are not parsed or semantically analyzed. In targeted runs, they are reported on stdout as `Skipped: <file> (ignored by config)` or `Skipped: <file> (no applicable steps)`. In runs without targets, these notices are silent unless `--verbose` is present.

When only some steps ignore a file, the remaining steps run without a skip notice by default. With `--verbose`, each ignored step is reported on stdout as `Skipped step: [<label>] <file> (ignored)`. Skip notices are plain text, not finding annotations.

```shell
./linter src/foo.nim                 # one file
./linter 'src/module/*'              # a glob pattern
./linter src/a.nim src/b.nim         # several files
```

Quote glob patterns so your shell does not expand them first; Lint expands them itself, which keeps the behaviour the same on every platform.

## Linting specific lines

Append `:line` or `:start-end` to a file path to report only findings on those lines:

```shell
./linter src/foo.nim:10              # only line 10
./linter src/foo.nim:10-12           # lines 10 through 12
./linter src/foo.nim:10-12,40        # several ranges
```

This is useful when you want to check a change without being told about everything that was already wrong in the file.

## GitHub annotations

Human-readable output is always printed. Pass `--github-annotations` to additionally emit GitHub Actions workflow commands so findings can appear as source annotations:

```shell
./linter --github-annotations src/foo.nim
```

Annotations are disabled by default. When enabled, GitHub may also display their messages in the log alongside the readable findings. Hints become warning annotations; errors become error annotations. Per-file and overall counts count findings once, regardless of annotations. The old `--format` option and `-f` alias are no longer supported.

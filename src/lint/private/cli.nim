# Copyright 2026 Status Research & Development GmbH
# Licensed under either of
#
#  * Apache License, version 2.0, ([LICENSE-APACHE](LICENSE-APACHE) or http://www.apache.org/licenses/LICENSE-2.0)
#  * MIT license ([LICENSE-MIT](LICENSE-MIT) or http://opensource.org/licenses/MIT)
#
# at your option. This file may not be copied, modified, or distributed except according to those terms.

## Command-line arguments.
##
## The executable takes optional positional arguments that narrow the config's
## `sources` for this run, while respecting `ignoredPatterns`. Each argument is one of:
##
##   src/foo.nim          a file
##   src/module/*         a glob pattern
##   src/foo.nim:10-12    a file, restricted to line ranges
##
## With no arguments the config's sources are used.

import std/[parseopt, strutils]

## Command-line usage, supported options, and exit codes.
const helpText* = """Usage: linter [options] [target...]

Lint the files selected by the config's `sources`, optionally narrowed to the
command-line targets.

Targets:
  path/to/file.nim        a single file
  path/to/dir             a directory, linted recursively
  path/to/dir/*.nim       a glob pattern, expanded by Lint
  path/to/file.nim:10-12  a file, restricted to line ranges

  Targets narrow the config's `sources` and respect global and step-level
  `ignoredPatterns`. Files outside `sources` are skipped with a notice.
  Quote glob patterns so the shell does not expand them first.
  Fully skipped files are reported for targeted or verbose runs.
  --verbose also names skipped steps.

  Glob patterns are always written in UNIX form, with `/` as the separator, even
  on Windows.

Options:
      --github-annotations  emit GitHub annotations in addition to the report
      --report:PATH       write a structured JSONL report to PATH
  -s, --semantic          run semantic checks in addition to ordinary checks
  -v, --verbose           report progress and skipped steps per file
  -h, --help              show this message and exit

Color:
  Status labels use color only when stdout is a terminal.
  Set NO_COLOR (even empty) or TERM=dumb to disable color.

Exit codes:
  0  no errors; hints may still have been reported
  1  at least one error finding, or an invalid CLI option
  2  a source file could not be parsed
  3  nothing to lint: no file matched the sources or the targets
  4  a check raised an exception
"""

type
  Target* = object ## One thing to lint.
    path*: string ## A file or a glob pattern.
    lines*: seq[tuple[first, last: int]] ## Empty means the whole file.

  Options* = object ## Everything the command line can say.
    targets*: seq[Target]
    githubAnnotations*: bool ## Emit GitHub annotations as well as readable output.
    reportPath*: string ## Optional destination for a structured JSONL report.
    help*: bool ## `--help` or `-h` was given.
    error*: string ## Invalid option or missing option value.
    semantic*: bool ## Enable semantic checks for this run.
    verbose*: bool ## Report per-file progress as it happens.

proc parseRanges(s: string): seq[tuple[first, last: int]] =
  ## Parses `10-12,40` into ranges. Returns an empty seq when `s` is not a
  ## range list, which is how a Windows path like `C:\src\a.nim` stays a path.

  for part in s.split(','):
    let bounds = part.split('-')

    if len(bounds) > 2:
      return

    var first, last: int

    try:
      first = parseInt(bounds[0])
      last =
        if len(bounds) == 2:
          parseInt(bounds[1])
        else:
          first
    except ValueError:
      return

    if first < 1 or last < first:
      return

    result.add((first, last))

proc parseTarget*(arg: string): Target =
  ## Splits an argument into a path and optional line ranges.
  ##
  ## The split is on the last `:`, and only when the suffix parses as ranges, so
  ## paths containing colons (Windows drive letters) are left alone.

  let colonPosition = arg.rfind(':')

  if colonPosition <= 0:
    Target(path: arg)
  else:
    let
      path = arg[0 ..< colonPosition]
      ranges = parseRanges(arg[colonPosition + 1 .. ^1])

    if len(ranges) == 0:
      Target(path: arg)
    else:
      Target(path: path, lines: ranges)

proc parseOptions*(args: seq[string]): Options =
  ## Parses targets, the report path, and optional run flags.

  for kind, key, val in getopt(args):
    case kind
    of cmdEnd:
      break
    of cmdArgument:
      result.targets.add(parseTarget(key))
    of cmdShortOption, cmdLongOption:
      case key
      of "github-annotations":
        result.githubAnnotations = true
      of "report":
        if len(val) == 0:
          result.error = "--report requires a path"
        else:
          result.reportPath = val
      of "semantic", "s":
        result.semantic = true
      of "verbose", "v":
        result.verbose = true
      of "help", "h":
        result.help = true
      else:
        result.error = "unknown option: " & key

proc inRanges*(line: int, ranges: seq[tuple[first, last: int]]): bool =
  ## True when `line` falls in any of `ranges`. An empty list matches everything.

  if len(ranges) == 0:
    return true

  for r in ranges:
    if line >= r.first and line <= r.last:
      return true

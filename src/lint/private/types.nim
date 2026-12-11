# Copyright 2026 Status Research & Development GmbH
# Licensed under either of
#
#  * Apache License, version 2.0, ([LICENSE-APACHE](LICENSE-APACHE) or http://www.apache.org/licenses/LICENSE-2.0)
#  * MIT license ([LICENSE-MIT](LICENSE-MIT) or http://opensource.org/licenses/MIT)
#
# at your option. This file may not be copied, modified, or distributed except according to those terms.

## Core types shared by the library, the linters, and the config file.
##
## The types a linter author needs are re-exported by `lint`. The rest are
## internal to the runner and the config macro.

import compiler/ast

type
  Severity* {.pure.} = enum ## Reporting level assigned by the config to a check.
    hint
    error

  Finding* = object
    ## What a check returns. Deliberately carries no severity, no label, and
    ## no file path: the runner stamps those.
    line*: int
    col*: int
    msg*: string

  Check*[S] = object ## One check declared by a linter, bound to its settings type.
    run*: proc(source: string, ast: PNode, settings: S): seq[Finding]
    defaults*: S ## Used when a config declares the check without settings.

  SemCheck*[S] = object ## A check that additionally reads the typed AST.
    run*: proc(source: string, ast: PNode, typed: PNode, settings: S): seq[Finding]
    defaults*: S

  Linter* {.deprecated: "Construct checks with initCheck instead.".} = object
    ## Compatibility placeholder; checks are grouped by their Nim modules.

  StepSetting* = object
    ## Runtime form of one `check` or `semCheck` entry, with its settings,
    ## type-erased at the last moment.
    name*: string
    severity*: Severity
    case isSemantic*: bool
    of false:
      run*: proc(source: string, ast: PNode): seq[Finding]
    of true:
      semRun*: proc(source: string, ast: PNode, typed: PNode): seq[Finding]

  Step* = object ## One declared `step` block.
    label*: string
    ignoredPatterns*: seq[string]
    checks*: seq[StepSetting]

  Config* = object ## Source selection and ordered checking steps for a run.
    sources*: seq[string]
    ignoredPatterns*: seq[string]
    steps*: seq[Step]

proc initCheck*[S](
    run: proc(source: string, ast: PNode, settings: S): seq[Finding],
    defaults: S = default(S),
): Check[S] =
  ## Used by linter modules to declare one check, its settings type, and the
  ## settings to use when a config does not provide any.
  ##
  ## The check has no name of its own: a config refers to it by the identifier
  ## it binds the result to, and that identifier is what the report shows.

  Check[S](run: run, defaults: defaults)

proc initCheck*[S](
    run: proc(source: string, ast: PNode, typed: PNode, settings: S): seq[Finding],
    defaults: S = default(S),
): SemCheck[S] =
  ## Constructs a semantic check with its default settings.
  SemCheck[S](run: run, defaults: defaults)

{.push warning[Deprecated]: off.}
proc addCheck*[S](
    linter: Linter,
    run: proc(source: string, ast: PNode, settings: S): seq[Finding],
    defaults: S = default(S),
): Check[S] {.deprecated: "Use initCheck(run, defaults) instead.".} =
  ## Compatibility adapter for ordinary checks.
  initCheck(run, defaults)

proc addCheck*[S](
    linter: Linter,
    run: proc(ast: PNode, settings: S): seq[Finding],
    defaults: S = default(S),
): Check[S] {.
    deprecated:
      "Use initCheck with proc(source: string, ast: PNode, settings: S) to receive the original source text."
.} =
  ## Adapts a legacy AST-only callback; new checks also receive source text.
  initCheck(
    proc(source: string, ast: PNode, settings: S): seq[Finding] =
      run(ast, settings),
    defaults,
  )

proc addCheck*[S](
    linter: Linter,
    run: proc(source: string, ast: PNode, typed: PNode, settings: S): seq[Finding],
    defaults: S = default(S),
): SemCheck[S] {.deprecated: "Use initCheck(run, defaults) instead.".} =
  ## Compatibility adapter for semantic checks.
  initCheck(run, defaults)

{.pop.}

proc toFinding*(node: PNode, msg: string): Finding =
  ## Builds a finding located at a node.

  Finding(line: int(node.info.line), col: int(node.info.col), msg: msg)

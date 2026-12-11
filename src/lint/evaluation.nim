# Copyright 2026 Status Research & Development GmbH
# Licensed under either of
#
#  * Apache License, version 2.0, ([LICENSE-APACHE](LICENSE-APACHE) or http://www.apache.org/licenses/LICENSE-2.0)
#  * MIT license ([LICENSE-MIT](LICENSE-MIT) or http://opensource.org/licenses/MIT)
#
# at your option. This file may not be copied, modified, or distributed except according to those terms.

## Evaluate a lint configuration without formatting output or terminating the process.

import std/[os, strutils, sequtils, algorithm, tables, monotimes, times]
import glob
import compiler/[ast, parser, idents, options]
import compiler/lineinfos except Severity
import ./private/[types, cli, suppress, semanalysis]

export types.Severity, types.Config, types.Step, types.StepSetting
export cli.Target

type
  ExitMode* {.pure.} = enum ## Process exit codes for completed or interrupted runs.
    emClean = 0
    emErrorsFound = 1
    emParseError = 2
    emNoSources = 3
    emCheckError = 4

  ReportedFinding* = object ## A finding attributed to its check and source file.
    severity*: Severity
    stepLabel*: string
    checkName*: string
    file*: string
    finding*: Finding

  StepReport* = object ## Findings produced by one step for one file.
    label*: string
    findings*: seq[ReportedFinding]

  FileReport* = object ## Ordered step reports for a selected file.
    file*: string
    stepReports*: seq[StepReport]
    incomplete*: bool ## Some enabled checks could not run for this file.
    elapsed*: Duration

  RunReport* = object ## Ordered file reports collected during a run.
    fileReports*: seq[FileReport]
    elapsed*: Duration
    checksRun*: int ## Check invocations started, including a crashing invocation.
    checksSkipped*: int ## Check invocations skipped for selected in-scope files.

  RunEventKind* {.pure.} = enum ## Execution notifications, independent of presentation.
    noSources
    semanticSkipped
    outsideSources
    fileIgnored
    stepIgnored
    noApplicableSteps
    analyzing
    checking
    diagnostic
    semanticUnavailable
    checkFailed
    fileCompleted

  RunEvent* = object ## Context for an execution notification; unused fields are empty.
    kind*: RunEventKind
    file*: string
    stepLabel*: string
    checkName*: string
    message*: string
    checkNames*: seq[string]
    line*: int
    col*: int
    fileReport*: FileReport ## Populated only for `fileCompleted`.

  RunResult* = object ## Completed files, execution events, and termination status.
    report*: RunReport
    events*: seq[RunEvent]
    exitMode*: ExitMode
    complete*: bool ## False when a check failure interrupts execution.

  ParseFailure* = object of CatchableError ## A parser error the evaluator can report.

proc normalize(path: string): string =
  if path.startsWith("./"):
    path[2 .. ^1]
  else:
    path

proc isIgnored(file: string, patterns: seq[string]): bool =
  for pattern in patterns:
    let path =
      if pattern.isAbsolute:
        absolutePath(file)
      else:
        relativePath(file, getCurrentDir())
    if normalize(path).matches(normalize(pattern)):
      return true

proc nimFiles(pattern: string): seq[string] =
  for path in walkGlob(pattern, options = {Files, FileLinks, DirLinks, Hidden}):
    if splitFile(path).ext == ".nim":
      result.add(normalize(path))

proc collectFiles(paths: seq[string]): seq[string] =
  for path in paths:
    if dirExists(path):
      for file in nimFiles("$#/**" % path):
        result.addUnique(file)
    else:
      for file in nimFiles(path):
        result.addUnique(file)
  result.sort()

proc raiseParseError(conf: ConfigRef, info: TLineInfo, msg: TMsgKind, arg: string) =
  raise newException(ParseFailure, "(" & $info.line & ", " & $info.col & ") " & arg)

proc parseFile(path: string): tuple[ast: PNode, source: string] =
  let
    src = readFile(path)
    cache = newIdentCache()
    conf = newPartialConfigRef()
  result.ast = parseString(src, cache, conf, path, errorHandler = raiseParseError)
  result.source = src

proc exitMode*(report: RunReport): ExitMode =
  ## Returns errors-found if a finding has error severity, otherwise clean.
  for fileReport in report.fileReports:
    for stepReport in fileReport.stepReports:
      for finding in stepReport.findings:
        if finding.severity == Severity.error:
          return ExitMode.emErrorsFound
  ExitMode.emClean

proc evaluate*(
    config: Config,
    targets: seq[Target] = @[],
    semantic = false,
    onEvent: proc(event: RunEvent) {.gcsafe.} = nil,
): RunResult =
  ## Evaluate files selected by a config and optional narrowing targets.
  ## Events are retained and optionally delivered immediately, including completed
  ## files before a later check fails. Check exceptions become an incomplete result;
  ## source read/parse failures are recorded per file; discovery failures propagate.
  ## Semantic analysis executes Nim compile-time code.
  let runStarted = getMonoTime()
  var outcome = RunResult(complete: true)

  proc emit(event: RunEvent) =
    outcome.events.add(event)
    if onEvent != nil:
      onEvent(event)

  let
    sources = collectFiles(config.sources)
    files =
      if len(targets) == 0:
        sources
      else:
        collectFiles(targets.mapIt(it.path))
    sourcePaths = sources.mapIt(normalizedPath(absolutePath(it)))

  if len(files) == 0:
    emit(RunEvent(kind: RunEventKind.noSources))
    outcome.report.elapsed = getMonoTime() - runStarted
    outcome.exitMode = ExitMode.emNoSources
    return outcome

  if not semantic:
    var skipped: seq[string]
    for step in config.steps:
      for check in step.checks:
        if check.isSemantic:
          skipped.addUnique(check.name)
    if len(skipped) > 0:
      emit(RunEvent(kind: RunEventKind.semanticSkipped, checkNames: skipped))

  var rangesByPath: Table[string, seq[tuple[first, last: int]]]
  for target in targets:
    if len(target.lines) > 0:
      rangesByPath[normalizedPath(absolutePath(target.path))] = target.lines

  for file in files:
    if normalizedPath(absolutePath(file)) notin sourcePaths:
      emit(RunEvent(kind: RunEventKind.outsideSources, file: file))
      continue
    if isIgnored(file, config.ignoredPatterns):
      for step in config.steps:
        outcome.report.checksSkipped += len(step.checks)
      emit(RunEvent(kind: RunEventKind.fileIgnored, file: file))
      continue

    var applicableSteps: seq[Step]
    for step in config.steps:
      if isIgnored(file, step.ignoredPatterns):
        outcome.report.checksSkipped += len(step.checks)
        emit(
          RunEvent(kind: RunEventKind.stepIgnored, file: file, stepLabel: step.label)
        )
      else:
        applicableSteps.add(step)
    if len(applicableSteps) == 0:
      emit(RunEvent(kind: RunEventKind.noApplicableSteps, file: file))
      continue

    let fileStarted = getMonoTime()
    let fileRanges = rangesByPath.getOrDefault(normalizedPath(absolutePath(file)))
    var
      fileReport = FileReport(file: file)
      ast: PNode
      source: string
      sourceLines: seq[string]
      parseFailed = false

    try:
      (ast, source) = parseFile(file)
      sourceLines = source.splitLines()
    except CatchableError as e:
      parseFailed = true
      for step in applicableSteps:
        outcome.report.checksSkipped += len(step.checks)
      fileReport.stepReports.add(
        StepReport(
          label: "runner",
          findings: @[
            ReportedFinding(
              severity: Severity.error,
              stepLabel: "runner",
              file: file,
              finding: Finding(line: 0, col: 0, msg: "parse error: " & e.msg),
            )
          ],
        )
      )
      outcome.exitMode = ExitMode.emParseError

    if not parseFailed:
      var analyzed: SemResult
      if semantic:
        block analyze:
          for step in applicableSteps:
            for check in step.checks:
              if check.isSemantic:
                emit(RunEvent(kind: RunEventKind.analyzing, file: file))
                analyzed = analyzeFile(
                  file,
                  proc(diagnostic: SemDiagnostic) {.gcsafe.} =
                    emit(
                      RunEvent(
                        kind: RunEventKind.diagnostic,
                        file: diagnostic.file,
                        line: diagnostic.line,
                        col: diagnostic.col,
                        message: diagnostic.message,
                      )
                    ),
                )
                break analyze

      emit(RunEvent(kind: RunEventKind.checking, file: file))
      for step in applicableSteps:
        var stepReport = StepReport(label: step.label)
        for check in step.checks:
          if check.isSemantic:
            if not semantic:
              inc outcome.report.checksSkipped
              continue
            if analyzed.tree.isNil:
              inc outcome.report.checksSkipped
              fileReport.incomplete = true
              emit(
                RunEvent(
                  kind: RunEventKind.semanticUnavailable,
                  file: file,
                  stepLabel: step.label,
                  checkName: check.name,
                )
              )
              continue

          var findings: seq[Finding]
          inc outcome.report.checksRun
          try:
            findings =
              if check.isSemantic:
                check.semRun(source, ast, analyzed.tree)
              else:
                check.run(source, ast)
          except Exception as e:
            # Checks are an extension boundary: preserve completed file reports
            # even when an extension raises a Defect rather than CatchableError.
            emit(
              RunEvent(
                kind: RunEventKind.checkFailed,
                file: file,
                stepLabel: step.label,
                checkName: check.name,
                message: e.msg,
              )
            )
            outcome.report.elapsed = getMonoTime() - runStarted
            outcome.exitMode = ExitMode.emCheckError
            outcome.complete = false
            return outcome
          for finding in findings:
            if len(fileRanges) > 0 and not inRanges(finding.line, fileRanges):
              continue
            if isSuppressed(sourceLines, finding.line):
              continue
            stepReport.findings.add(
              ReportedFinding(
                severity: check.severity,
                stepLabel: step.label,
                checkName: check.name,
                file: file,
                finding: finding,
              )
            )
        fileReport.stepReports.add(stepReport)

    fileReport.elapsed = getMonoTime() - fileStarted
    outcome.report.fileReports.add(fileReport)
    emit(RunEvent(kind: RunEventKind.fileCompleted, file: file, fileReport: fileReport))

  outcome.report.elapsed = getMonoTime() - runStarted
  if outcome.exitMode != ExitMode.emParseError:
    outcome.exitMode = outcome.report.exitMode
  outcome

# Copyright 2026 Status Research & Development GmbH
# Licensed under either of
#
#  * Apache License, version 2.0, ([LICENSE-APACHE](LICENSE-APACHE) or http://www.apache.org/licenses/LICENSE-2.0)
#  * MIT license ([LICENSE-MIT](LICENSE-MIT) or http://opensource.org/licenses/MIT)
#
# at your option. This file may not be copied, modified, or distributed except according to those terms.

## The runner: walks sources, parses files, runs steps, assembles reports.

import std/[algorithm, os, strutils, tables, sequtils, terminal, json, monotimes, times]

import glob

import compiler/[ast, parser, idents, options]
import compiler/lineinfos except Severity

import ./[cli, suppress, types]
import ./semanalysis

type
  ExitMode* {.pure.} = enum ## Process exit codes for completed or interrupted runs.
    emClean = 0
    emErrorsFound = 1
    emParseError = 2
    emNoSources = 3
    emCheckError = 4

  ReportedFinding* = object ## A finding with everything the runner knows attached.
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
    elapsed*: Duration ## Time spent parsing, analyzing, and checking this file.

  RunReport* = object ## Ordered file reports collected during a run.
    fileReports*: seq[FileReport]
    elapsed*: Duration ## Total elapsed run time, including source discovery.
    checksRun*: int ## Check invocations started, including a crashing invocation.
    checksSkipped*: int ## Check invocations skipped for selected in-scope files.

  ParseFailure* = object of CatchableError ## A parser error the runner can report.

proc normalize(path: string): string =
  ## The glob library matches against patterns without a leading `./`.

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
  ## Expands a glob pattern to the `.nim` files it matches.

  for path in walkGlob(pattern, options = {Files, FileLinks, DirLinks, Hidden}):
    if splitFile(path).ext == ".nim":
      result.add(normalize(path))

proc collectFiles(paths: seq[string]): seq[string] =
  ## Expands file, directory, and glob paths in ascending path order.

  for path in paths:
    if dirExists(path):
      for file in nimFiles("$#/**" % path):
        result.addUnique(file)
    else:
      for file in nimFiles(path):
        result.addUnique(file)

  result.sort()

proc raiseParseError(conf: ConfigRef, info: TLineInfo, msg: TMsgKind, arg: string) =
  ## The default parser error handler calls `quit`, which would kill the whole
  ## run on one bad file. Raise instead so the runner can report it.

  raise newException(ParseFailure, "(" & $info.line & ", " & $info.col & ") " & arg)

proc parseFile(path: string): tuple[ast: PNode, source: string] =
  let
    src = readFile(path)
    cache = newIdentCache()
    conf = newPartialConfigRef()

  result.ast = parseString(src, cache, conf, path, errorHandler = raiseParseError)
  result.source = src

proc renderFinding(finding: ReportedFinding): string =
  "[$1][$2][$3][$4:$5:$6] $7" % [
    finding.stepLabel,
    finding.checkName,
    $finding.severity,
    finding.file,
    $finding.finding.line,
    $finding.finding.col,
    finding.finding.msg,
  ]

proc escapeWorkflowCommand(value: string, property = false): string =
  ## Escapes GitHub Actions workflow-command data: percent signs and CR/LF.
  ## Property values additionally escape colons and commas.

  let escaped = value.multiReplace(("%", "%25"), ("\r", "%0D"), ("\n", "%0A"))

  if property:
    escaped.multiReplace((":", "%3A"), (",", "%2C"))
  else:
    escaped

proc renderGithubAnnotation(finding: ReportedFinding): string =
  ## A GitHub Actions workflow command, which the runner turns into an inline
  ## annotation on the pull request.

  let
    kind = if finding.severity == Severity.error: "error" else: "warning"
    title = finding.stepLabel & "/" & finding.checkName
    file = escapeWorkflowCommand(finding.file, property = true)
    escapedTitle = escapeWorkflowCommand(title, property = true)
    message = escapeWorkflowCommand(finding.finding.msg)
    line = max(1, finding.finding.line)
    col = max(1, finding.finding.col + 1)

  "::$1 file=$2,line=$3,col=$4,title=$5::$6" %
    [kind, file, $line, $col, escapedTitle, message]

proc countHintsAndErrors(report: FileReport): tuple[hints, errors: int] =
  for stepReport in report.stepReports:
    for finding in stepReport.findings:
      case finding.severity
      of Severity.hint:
        inc result.hints
      of Severity.error:
        inc result.errors

proc formatDuration(duration: Duration): string =
  if duration < initDuration(milliseconds = 1):
    "<1 millisecond"
  else:
    let milliseconds = (duration + initDuration(microseconds = 500)).inMilliseconds
    $initDuration(milliseconds = milliseconds)

proc renderStatusLabel(text: string, color: bool, foreground: ForegroundColor): string =
  if color:
    ansiForegroundColorCode(foreground) & text & ansiResetCode
  else:
    text

proc renderCounts(hints, errors: int): string =
  var counts: seq[string]
  if hints > 0:
    counts.add("hints: $1" % [$hints])
  if errors > 0:
    counts.add("errors: $1" % [$errors])
  counts.join(", ")

proc renderFileReport(
    report: FileReport, githubAnnotations: bool, color = false
): string =
  let
    (hints, errors) = report.countHintsAndErrors
    summary =
      if hints + errors > 0:
        let counts = renderCounts(hints, errors)
        if report.incomplete:
          counts & " (" & renderStatusLabel("INCOMPLETE", color, fgYellow) & ")"
        else:
          counts
      elif report.incomplete:
        renderStatusLabel("INCOMPLETE", color, fgYellow)
      else:
        renderStatusLabel("OK", color, fgGreen)

  result.add("$1    $2 ($3)\n" % [report.file, summary, formatDuration(report.elapsed)])

  for stepReport in report.stepReports:
    for finding in stepReport.findings:
      result.add(renderFinding(finding) & "\n")
      if githubAnnotations:
        result.add(renderGithubAnnotation(finding) & "\n")

proc countRunTotals(report: RunReport): tuple[hints, errors, incompleteFiles: int] =
  for fileReport in report.fileReports:
    let counts = fileReport.countHintsAndErrors

    result.hints += counts.hints
    result.errors += counts.errors

    if fileReport.incomplete:
      inc result.incompleteFiles

proc renderTotals(report: RunReport): string =
  let totals = report.countRunTotals
  result = "---\n"
  let counts = renderCounts(totals.hints, totals.errors)
  if len(counts) > 0:
    result.add(counts & "\n")
  else:
    result.add("no findings\n")
  result.add(
    "files checked: $1, checks run: $2, checks skipped: $3, incomplete files: $4\n" % [
      $len(report.fileReports),
      $report.checksRun,
      $report.checksSkipped,
      $totals.incompleteFiles,
    ]
  )
  result.add("total time: $1\n" % [formatDuration(report.elapsed)])

proc `$`*(report: RunReport, githubAnnotations = false, color = false): string =
  ## Renders per-file findings and totals, optionally adding GitHub annotations.

  for fileReport in report.fileReports:
    result.add(renderFileReport(fileReport, githubAnnotations, color))

  result.add(renderTotals(report))

proc writeFindings(reportFile: File, fileReport: FileReport) =
  ## Appends and flushes findings only after their file finishes checking.

  if reportFile == nil:
    return

  for stepReport in fileReport.stepReports:
    for finding in stepReport.findings:
      let record = %*{
        "type": "finding",
        "schemaVersion": 1,
        "file": finding.file,
        "step": finding.stepLabel,
        "check": finding.checkName,
        "severity": $finding.severity,
        "line": max(1, finding.finding.line),
        "column": max(1, finding.finding.col + 1),
        "message": finding.finding.msg,
      }
      reportFile.writeLine($record)

  reportFile.flushFile()

proc writeSummary(reportFile: File, report: RunReport, complete: bool, exitCode: int) =
  ## Terminates the JSONL stream; absence of a summary means interruption.

  if reportFile == nil:
    return

  let
    totals = report.countRunTotals
    record = %*{
      "type": "summary",
      "schemaVersion": 1,
      "complete": complete,
      "exitCode": exitCode,
      "hints": totals.hints,
      "errors": totals.errors,
      "filesChecked": len(report.fileReports),
      "incompleteFiles": totals.incompleteFiles,
      "checksRun": report.checksRun,
      "checksSkipped": report.checksSkipped,
      "elapsedMs": report.elapsed.inMilliseconds,
      "elapsed": formatDuration(report.elapsed),
    }

  reportFile.writeLine($record)
  reportFile.flushFile()

proc exitMode*(report: RunReport): ExitMode =
  ## Returns errors-found if a finding has error severity, otherwise clean.

  for fileReport in report.fileReports:
    for stepReport in fileReport.stepReports:
      for finding in stepReport.findings:
        if finding.severity == Severity.error:
          return ExitMode.emErrorsFound

  ExitMode.emClean

proc run*(
    config: Config,
    targets: seq[Target] = @[],
    githubAnnotations = false,
    semantic = false,
    verbose = false,
    reportPath = "",
) =
  ## Runs the config and exits with the code for the resulting exit mode.
  ##
  ## `targets` narrow the config's sources; they cannot expand the scope.

  let runStarted = getMonoTime()
  var
    exitCode = ExitMode.emClean
    report = RunReport()
    reportFile: File

  if len(reportPath) > 0:
    reportFile = open(reportPath, fmWrite)

  defer:
    if reportFile != nil:
      reportFile.close()

  let
    sources = collectFiles(config.sources)
    files =
      if len(targets) == 0:
        sources
      else:
        collectFiles(targets.mapIt(it.path))
    sourcePaths = sources.mapIt(normalizedPath(absolutePath(it)))

  if len(files) == 0:
    stderr.writeLine("no sources to lint")
    report.elapsed = getMonoTime() - runStarted
    reportFile.writeSummary(
      report, complete = true, exitCode = ord(ExitMode.emNoSources)
    )
    quit(ord(ExitMode.emNoSources))

  if not semantic:
    var skipped: seq[string]
    for step in config.steps:
      for check in step.checks:
        if check.isSemantic:
          skipped.addUnique(check.name)
    if len(skipped) > 0:
      stderr.writeLine(
        "warning: semantic checks skipped (" & skipped.join(", ") &
          "); pass --semantic to run them"
      )

  let color = stdout.isatty() and not existsEnv("NO_COLOR") and getEnv("TERM") != "dumb"

  # Line ranges requested on the command line, keyed by path.
  var rangesByPath: Table[string, seq[tuple[first, last: int]]]
  for target in targets:
    if len(target.lines) > 0:
      rangesByPath[normalizedPath(absolutePath(target.path))] = target.lines

  for file in files:
    if normalizedPath(absolutePath(file)) notin sourcePaths:
      stdout.writeLine("Skipped: " & file & " (outside configured sources)")
      continue
    if isIgnored(file, config.ignoredPatterns):
      for step in config.steps:
        report.checksSkipped += len(step.checks)
      if len(targets) > 0 or verbose:
        stdout.writeLine("Skipped: " & file & " (ignored by config)")
      continue

    var applicableSteps: seq[Step]
    for step in config.steps:
      if isIgnored(file, step.ignoredPatterns):
        report.checksSkipped += len(step.checks)
        if verbose:
          stdout.writeLine("Skipped step: [" & step.label & "] " & file & " (ignored)")
      else:
        applicableSteps.add(step)
    if len(applicableSteps) == 0:
      if len(targets) > 0 or verbose:
        stdout.writeLine("Skipped: " & file & " (no applicable steps)")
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
        report.checksSkipped += len(step.checks)
      fileReport.stepReports.add(
        StepReport(
          label: "runner",
          findings: @[
            ReportedFinding(
              severity: Severity.error,
              stepLabel: "runner",
              checkName: "",
              file: file,
              finding: Finding(line: 0, col: 0, msg: "parse error: " & e.msg),
            )
          ],
        )
      )
      exitCode = ExitMode.emParseError

    if not parseFailed:
      var analyzed: semanalysis.SemResult
      if semantic:
        block analyze:
          for step in applicableSteps:
            for check in step.checks:
              if check.isSemantic:
                if verbose:
                  stderr.writeLine("Semantic analysis: " & file)
                  stderr.flushFile()
                analyzed = semanalysis.analyzeFile(
                  file,
                  proc(diagnostic: SemDiagnostic) {.gcsafe.} =
                    let location =
                      if len(diagnostic.file) == 0:
                        ""
                      elif diagnostic.line > 0:
                        "$1:$2:$3: " %
                          [diagnostic.file, $diagnostic.line, $diagnostic.col]
                      else:
                        diagnostic.file & ": "
                    stderr.writeLine("warning: " & location & diagnostic.message)
                    stderr.flushFile(),
                )
                break analyze

      if verbose:
        stderr.writeLine("Checking: " & file)
        stderr.flushFile()

      for step in applicableSteps:
        var stepReport = StepReport(label: step.label)
        for check in step.checks:
          if check.isSemantic:
            if not semantic:
              inc report.checksSkipped
              continue
            if analyzed.tree.isNil:
              inc report.checksSkipped
              fileReport.incomplete = true
              stderr.writeLine(
                "warning: [$1][$2] $3: semantic check could not run; no typed tree available" %
                  [step.label, check.name, file]
              )
              continue

          var findings: seq[Finding]
          inc report.checksRun
          try:
            findings =
              if check.isSemantic:
                check.semRun(source, ast, analyzed.tree)
              else:
                check.run(source, ast)
          except Exception as e:
            stderr.writeLine(
              "check error: [$1][$2] $3: $4" % [step.label, check.name, file, e.msg]
            )
            report.elapsed = getMonoTime() - runStarted
            reportFile.writeSummary(
              report, complete = false, exitCode = ord(ExitMode.emCheckError)
            )
            quit(ord(ExitMode.emCheckError))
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
    report.fileReports.add(fileReport)
    stdout.write(renderFileReport(fileReport, githubAnnotations, color))
    stdout.flushFile()
    reportFile.writeFindings(fileReport)

  report.elapsed = getMonoTime() - runStarted
  stdout.write(renderTotals(report))

  let mode = report.exitMode

  if exitCode != ExitMode.emParseError:
    exitCode = mode

  reportFile.writeSummary(report, complete = true, exitCode = ord(exitCode))
  quit(ord(exitCode))

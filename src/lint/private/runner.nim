# Copyright 2026 Status Research & Development GmbH
# Licensed under either of
#
#  * Apache License, version 2.0, ([LICENSE-APACHE](LICENSE-APACHE) or http://www.apache.org/licenses/LICENSE-2.0)
#  * MIT license ([LICENSE-MIT](LICENSE-MIT) or http://opensource.org/licenses/MIT)
#
# at your option. This file may not be copied, modified, or distributed except according to those terms.

## CLI presentation and process termination for the typed evaluator.

import std/[os, strutils, json, times, terminal]
import ./[types, cli]
import ../evaluation

export evaluation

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
  let escaped = value.multiReplace(("%", "%25"), ("\r", "%0D"), ("\n", "%0A"))
  if property:
    escaped.multiReplace((":", "%3A"), (",", "%2C"))
  else:
    escaped

proc renderGithubAnnotation(finding: ReportedFinding): string =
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

proc run*(
    config: Config,
    targets: seq[Target] = @[],
    githubAnnotations = false,
    semantic = false,
    verbose = false,
    reportPath = "",
) =
  ## Evaluates the config, streams its reports, and exits with the resulting code.
  var reportFile: File
  if len(reportPath) > 0:
    reportFile = open(reportPath, fmWrite)
  defer:
    if reportFile != nil:
      reportFile.close()

  let color = stdout.isatty() and not existsEnv("NO_COLOR") and getEnv("TERM") != "dumb"
  let outcome = evaluate(
    config,
    targets,
    semantic,
    proc(event: RunEvent) {.gcsafe.} =
      case event.kind
      of RunEventKind.noSources:
        stderr.writeLine("no sources to lint")
      of RunEventKind.semanticSkipped:
        stderr.writeLine(
          "warning: semantic checks skipped (" & event.checkNames.join(", ") &
            "); pass --semantic to run them"
        )
      of RunEventKind.outsideSources:
        stdout.writeLine("Skipped: " & event.file & " (outside configured sources)")
      of RunEventKind.fileIgnored:
        if len(targets) > 0 or verbose:
          stdout.writeLine("Skipped: " & event.file & " (ignored by config)")
      of RunEventKind.stepIgnored:
        if verbose:
          stdout.writeLine(
            "Skipped step: [" & event.stepLabel & "] " & event.file & " (ignored)"
          )
      of RunEventKind.noApplicableSteps:
        if len(targets) > 0 or verbose:
          stdout.writeLine("Skipped: " & event.file & " (no applicable steps)")
      of RunEventKind.analyzing, RunEventKind.checking:
        if verbose:
          let prefix =
            if event.kind == RunEventKind.analyzing:
              "Semantic analysis: "
            else:
              "Checking: "
          stderr.writeLine(prefix & event.file)
          stderr.flushFile()
      of RunEventKind.diagnostic:
        let location =
          if len(event.file) == 0:
            ""
          elif event.line > 0:
            "$1:$2:$3: " % [event.file, $event.line, $event.col]
          else:
            event.file & ": "
        stderr.writeLine("warning: " & location & event.message)
        stderr.flushFile()
      of RunEventKind.semanticUnavailable:
        stderr.writeLine(
          "warning: [$1][$2] $3: semantic check could not run; no typed tree available" %
            [event.stepLabel, event.checkName, event.file]
        )
      of RunEventKind.checkFailed:
        stderr.writeLine(
          "check error: [$1][$2] $3: $4" %
            [event.stepLabel, event.checkName, event.file, event.message]
        )
      of RunEventKind.fileCompleted:
        stdout.write(renderFileReport(event.fileReport, githubAnnotations, color))
        stdout.flushFile()
        reportFile.writeFindings(event.fileReport),
  )
  if outcome.complete and outcome.exitMode != ExitMode.emNoSources:
    stdout.write(renderTotals(outcome.report))
  reportFile.writeSummary(outcome.report, outcome.complete, ord(outcome.exitMode))
  quit(ord(outcome.exitMode))

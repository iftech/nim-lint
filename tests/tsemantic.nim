import std/[assertions, os, sequtils]
when defined(windows):
  import std/osproc
import lint
import lint/evaluation
import fixtures/example/linters/stringifylinter

when defined(windows):
  if paramCount() == 0:
    # Nim's `-r` reports only failure, hiding native Windows exception codes.
    let child = execCmdEx(quoteShell(getAppFilename()) & " --child")
    stdout.write(child.output)
    stdout.flushFile()
    doAssert child.exitCode == 0,
      "semantic subprocess exit code: " & $child.exitCode
    quit(0)

const fixtureDir = currentSourcePath().parentDir / "fixtures/semantic"
let
  resolvedFixture = fixtureDir / "resolved.nim"
  partialFixture = fixtureDir / "partial.nim"
  laterFixture = fixtureDir / "later.nim"

var config = lintConfig:
  sources = ["input.nim"]
  step "Semantic":
    semCheck customDollar:
      severity = error
config.sources = @[resolvedFixture]

block resolved_symbols:
  let outcome = evaluate(config, semantic = true)
  doAssert outcome.complete and outcome.exitMode == ExitMode.emErrorsFound,
    $outcome
  let findings = outcome.report.fileReports[0].stepReports[0].findings
  doAssert findings.len == 1 and findings[0].finding.line == 4, $outcome
  doAssert outcome.events.allIt(it.kind != RunEventKind.diagnostic), $outcome.events

block partial_tree_and_later_files:
  var both = config
  both.sources = @[partialFixture, laterFixture]
  let outcome = evaluate(both, semantic = true)
  doAssert outcome.report.fileReports.len == 2, $outcome
  doAssert outcome.report.fileReports.allIt(it.stepReports[0].findings.len == 1),
    $outcome
  doAssert outcome.events.anyIt(it.kind == RunEventKind.diagnostic and it.line == 2),
    $outcome.events

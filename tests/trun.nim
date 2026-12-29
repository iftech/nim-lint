import std/[assertions, os, sequtils, strutils]
import compiler/ast
import lint
import lint/evaluation

type Settings = object
  line: int = 1

proc mark(source: string, ast: PNode, setting: Settings): seq[Finding] =
  @[Finding(line: setting.line, col: 0, msg: "marker")]
proc fail(source: string, ast: PNode, setting: Settings): seq[Finding] =
  raise newException(AssertionDefect, "broken check")
proc typed(source: string, ast, tree: PNode, setting: Settings): seq[Finding] =
  doAssert not tree.isNil
  mark(source, ast, setting)

let
  marker = initCheck(mark)
  broken = initCheck(fail)
  semantic = initCheck(typed)

const fixtureDir = currentSourcePath().parentDir / "fixtures/evaluate"

let
  inputFixture = fixtureDir / "input.nim"
  outsideFixture = fixtureDir / "outside.nim"
  ignoredFixture = fixtureDir / "ignored.nim"
  ignoredTxtFixture = fixtureDir / "ignored.txt"
  parseErrorFixture = fixtureDir / "a.nim"
  cleanFixture = fixtureDir / "b.nim"

block config_and_attribution:
  var config = lintConfig:
    sources = ["input.nim"]
    step "Policy":
      check marker:
        severity = error
      semCheck semantic:
        severity = hint
  config.sources = @[inputFixture]
  let outcome = evaluate(config)
  doAssert outcome.complete and outcome.exitMode == ExitMode.emErrorsFound
  doAssert outcome.report.checksRun == 1 and outcome.report.checksSkipped == 1
  let found = outcome.report.fileReports[0].stepReports[0].findings
  doAssert found.len == 1
  doAssert sameFile(found[0].file, inputFixture) and found[0].stepLabel == "Policy"
  doAssert found[0].checkName == "marker" and found[0].severity == Severity.error
  doAssert found[0].finding.line == 1

block filtering_and_defaults:
  var config = lintConfig:
    sources = ["input.nim"]
    step "Filter":
      check marker:
        settings:
          line = 2
  config.sources = @[inputFixture]
  doAssert evaluate(config).report.fileReports[0].stepReports[0].findings.len == 0
  var unsuppressed = config
  unsuppressed.steps[0].checks[0] = StepSetting(
    name: "marker", severity: Severity.hint, isSemantic: false,
    run: proc(source: string, ast: PNode): seq[Finding] = mark(source, ast, Settings()),
  )
  let selected = evaluate(unsuppressed, @[
    Target(path: inputFixture), Target(path: inputFixture, lines: @[(1, 1)])
  ])
  doAssert selected.report.fileReports.len == 1
  doAssert selected.report.fileReports[0].stepReports[0].findings.len == 1
  let ranged = evaluate(unsuppressed, @[Target(path: inputFixture, lines: @[(3, 3)])])
  doAssert ranged.report.fileReports[0].stepReports[0].findings.len == 0
  doAssert evaluate(config, @[Target(path: outsideFixture)]).report.checksRun == 0

block selection_and_ignores:
  var config = lintConfig:
    sources = ["input.nim"]
    ignoredPatterns = ["ignored.nim", "outside.nim"]
    step "Ignore":
      ignoredPatterns = ["input.nim"]
      check marker:
        severity = error
    step "Run":
      check marker:
        severity = hint
  config.sources = @[
    inputFixture, outsideFixture, ignoredFixture, ignoredTxtFixture
  ]
  config.ignoredPatterns = @[
    ignoredFixture.replace('\\', '/'), outsideFixture.replace('\\', '/')
  ]
  config.steps[0].ignoredPatterns = @[inputFixture.replace('\\', '/')]
  let outcome = evaluate(config)
  doAssert outcome.report.fileReports.len == 1
  doAssert sameFile(outcome.report.fileReports[0].file, inputFixture)
  doAssert outcome.report.checksRun == 1 and outcome.report.checksSkipped == 5
  doAssert outcome.exitMode == ExitMode.emClean
  doAssert evaluate(
    config, @[Target(path: fixtureDir / "missing.nim")]
  ).exitMode == ExitMode.emNoSources

block failures_and_incremental_results:
  var config = lintConfig:
    sources = ["a.nim", "b.nim"]
    step "Parse":
      check marker:
        severity = hint
  config.sources = @[parseErrorFixture, cleanFixture]
  let parsed = evaluate(config)
  doAssert parsed.complete and parsed.exitMode == ExitMode.emParseError
  doAssert parsed.report.fileReports.len == 2 and parsed.report.checksRun == 1
  var crashConfig = lintConfig:
    sources = ["a.nim", "b.nim"]
    step "Crash":
      check broken:
        severity = error
  crashConfig.sources = @[parseErrorFixture, cleanFixture]
  proc crashAndObserve(): RunResult =
    var completed: seq[string]
    result = evaluate(crashConfig, onEvent = proc(event: RunEvent) {.gcsafe.} =
      if event.kind == RunEventKind.fileCompleted:
        completed.add(event.file)
      elif event.kind == RunEventKind.checkFailed:
        doAssert completed.len == 1
    )
    doAssert completed.len == 1 and sameFile(completed[0], parseErrorFixture)
  let crashed = crashAndObserve()
  doAssert not crashed.complete and crashed.exitMode == ExitMode.emCheckError
  let completedEvents =
    crashed.events.filterIt(it.kind == RunEventKind.fileCompleted).mapIt(it.file)
  doAssert completedEvents.len == 1 and sameFile(completedEvents[0], parseErrorFixture)
  doAssert crashed.report.fileReports.len == 1
  doAssert crashed.events[^1].kind == RunEventKind.checkFailed

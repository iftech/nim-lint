import std/[assertions, os, tempfiles, sequtils]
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

let directory = createTempDir("lint-evaluate-", "")
let previous = getCurrentDir()
setCurrentDir(directory)
try:
  writeFile("input.nim", "discard\ndiscard #nolint\n")
  writeFile("outside.nim", "invalid @@@")

  block config_and_attribution:
    let config = lintConfig:
      sources = ["input.nim"]
      step "Policy":
        check marker:
          severity = error
        semCheck semantic:
          severity = hint
    let outcome = evaluate(config)
    doAssert outcome.complete and outcome.exitMode == ExitMode.emErrorsFound
    doAssert outcome.report.checksRun == 1 and outcome.report.checksSkipped == 1
    let found = outcome.report.fileReports[0].stepReports[0].findings
    doAssert found.len == 1
    doAssert found[0].file == "input.nim" and found[0].stepLabel == "Policy"
    doAssert found[0].checkName == "marker" and found[0].severity == Severity.error
    doAssert found[0].finding.line == 1

  block filtering_and_defaults:
    let config = lintConfig:
      sources = ["input.nim"]
      step "Filter":
        check marker:
          settings:
            line = 2
    doAssert evaluate(config).report.fileReports[0].stepReports[0].findings.len == 0
    var unsuppressed = config
    unsuppressed.steps[0].checks[0] = StepSetting(
      name: "marker", severity: Severity.hint, isSemantic: false,
      run: proc(source: string, ast: PNode): seq[Finding] = mark(source, ast, Settings()),
    )
    let selected = evaluate(unsuppressed, @[
      Target(path: "input.nim"), Target(path: "input.nim", lines: @[(1, 1)])
    ])
    doAssert selected.report.fileReports.len == 1
    doAssert selected.report.fileReports[0].stepReports[0].findings.len == 1
    let ranged = evaluate(unsuppressed, @[Target(path: "input.nim", lines: @[(3, 3)])])
    doAssert ranged.report.fileReports[0].stepReports[0].findings.len == 0
    doAssert evaluate(config, @[Target(path: "outside.nim")]).report.checksRun == 0

  block selection_and_ignores:
    writeFile("ignored.nim", "invalid @@@")
    writeFile("ignored.txt", "invalid @@@")
    let config = lintConfig:
      sources = ["."]
      ignoredPatterns = ["ignored.nim", "outside.nim"]
      step "Ignore":
        ignoredPatterns = ["input.nim"]
        check marker:
          severity = error
      step "Run":
        check marker:
          severity = hint
    let outcome = evaluate(config)
    doAssert outcome.report.fileReports.mapIt(it.file) == @["input.nim"]
    doAssert outcome.report.checksRun == 1 and outcome.report.checksSkipped == 5
    doAssert outcome.exitMode == ExitMode.emClean
    doAssert evaluate(config, @[Target(path: "missing.nim")]).exitMode == ExitMode.emNoSources

  block failures_and_incremental_results:
    writeFile("a.nim", "invalid @@@")
    writeFile("b.nim", "discard")
    let config = lintConfig:
      sources = ["a.nim", "b.nim"]
      step "Parse":
        check marker:
          severity = hint
    let parsed = evaluate(config)
    doAssert parsed.complete and parsed.exitMode == ExitMode.emParseError
    doAssert parsed.report.fileReports.len == 2 and parsed.report.checksRun == 1
    let crashConfig = lintConfig:
      sources = ["a.nim", "b.nim"]
      step "Crash":
        check broken:
          severity = error
    proc crashAndObserve(): RunResult =
      var completed: seq[string]
      result = evaluate(crashConfig, onEvent = proc(event: RunEvent) {.gcsafe.} =
        if event.kind == RunEventKind.fileCompleted:
          completed.add(event.file)
        elif event.kind == RunEventKind.checkFailed:
          doAssert completed == @["a.nim"]
      )
      doAssert completed == @["a.nim"]
    let crashed = crashAndObserve()
    doAssert not crashed.complete and crashed.exitMode == ExitMode.emCheckError
    doAssert crashed.events.filterIt(it.kind == RunEventKind.fileCompleted).mapIt(it.file) == @["a.nim"]
    doAssert crashed.report.fileReports.len == 1
    doAssert crashed.events[^1].kind == RunEventKind.checkFailed
finally:
  setCurrentDir(previous)
  removeDir(directory)

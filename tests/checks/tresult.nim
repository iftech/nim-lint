import std/[assertions, os, sequtils]
import lint
import lint/evaluation
import lint/checks/result

const fixture = currentSourcePath().parentDir / "fixtures/result.nim"

proc runFixture(config: Config, fixture: string): seq[ReportedFinding] =
  var current = config
  current.sources = @[fixture]
  let outcome = evaluate(current)
  doAssert outcome.complete, $outcome
  doAssert outcome.report.fileReports.len == 1, $outcome
  outcome.report.fileReports[0].stepReports[0].findings

let defaultConfig = lintConfig:
  sources = ["input.nim"]
  step "Result":
    check result:
      severity = hint

let found = runFixture(defaultConfig, fixture)

block explicit_result_is_not_reported:
  doAssert found.allIt(it.finding.line > 5)

block implicit_result_is_reported_in_each_routine:
  doAssert found.mapIt(it.finding.line) == @[8, 11, 14, 17, 20]

block custom_message:
  let config = lintConfig:
    sources = ["input.nim"]
    step "Result":
      check result:
        settings:
          findingMsg = "Avoid result"
  let custom = runFixture(config, fixture)
  doAssert custom[0].finding.msg == "Avoid result"

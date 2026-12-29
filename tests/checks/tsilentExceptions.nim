import std/[assertions, os, sequtils, strutils]
import lint
import lint/evaluation
import lint/checks/silent_exceptions

const fixture = currentSourcePath().parentDir / "fixtures/silentExceptions.nim"

block reports_silenced_exceptions:
  var config = lintConfig:
    sources = ["input.nim"]
    step "Silenced exceptions":
      check silentExceptions:
        severity = error
  config.sources = @[fixture]
  let outcome = evaluate(config)
  doAssert outcome.complete and outcome.exitMode == ExitMode.emErrorsFound
  let found = outcome.report.fileReports[0].stepReports[0].findings
  doAssert found.mapIt((it.finding.line, it.finding.col)) ==
    @[(5, 2), (11, 2), (17, 2)]
  doAssert found[0].checkName == "silentExceptions"
  doAssert found[0].severity == Severity.error
  doAssert "raiseAssert" in found[0].finding.msg
  doAssert "expect" in found[0].finding.msg

import std/[assertions, os, sequtils]
import lint
import lint/evaluation
import lint/checks/todo

const fixtureDir = currentSourcePath().parentDir / "fixtures/todo"

proc runFixture(config: Config, fixture: string): seq[ReportedFinding] =
  var current = config
  current.sources = @[fixture]
  let outcome = evaluate(current)
  doAssert outcome.complete, $outcome
  doAssert outcome.report.fileReports.len == 1, $outcome
  outcome.report.fileReports[0].stepReports[0].findings

proc locations(found: seq[ReportedFinding]): seq[tuple[line, col: int]] =
  found.mapIt((it.finding.line, it.finding.col))

let defaultConfig = lintConfig:
  sources = ["input.nim"]
  step "Todo":
    check todo:
      severity = hint

block valid_references:
  doAssert runFixture(defaultConfig, fixtureDir / "valid.nim").len == 0

block missing_references:
  doAssert locations(runFixture(defaultConfig, fixtureDir / "missing.nim")) ==
    @[(2, 2), (3, 2), (4, 2), (5, 2), (6, 2)]

block marker_position:
  doAssert locations(runFixture(defaultConfig, fixtureDir / "marker_position.nim")) ==
    @[(2, 4), (3, 12), (4, 3)]

block raw_source_and_custom_message:
  let config = lintConfig:
    sources = ["input.nim"]
    step "Todo":
      check todo:
        settings:
          findingMsg = "Link an issue"
  let found = runFixture(config, fixtureDir / "raw_source.nim")
  doAssert locations(found) == @[(2, 11)]
  doAssert found[0].finding.msg == "Link an issue"

block documentation_fixture:
  doAssert runFixture(defaultConfig, fixtureDir / "example.nim").mapIt(
    it.finding.line
  ) == @[8, 11, 14, 17, 20, 28, 35]

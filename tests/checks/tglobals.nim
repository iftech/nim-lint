import std/[assertions, os, sequtils]
import lint
import lint/evaluation
import lint/checks/globals

const fixtureDir = currentSourcePath().parentDir / "fixtures/globals"

proc runFixture(config: Config, fixture: string): seq[ReportedFinding] =
  var current = config
  current.sources = @[fixture]
  let outcome = evaluate(current)
  doAssert outcome.complete, $outcome
  doAssert outcome.report.fileReports.len == 1, $outcome
  outcome.report.fileReports[0].stepReports[0].findings

proc locations(found: seq[ReportedFinding]): seq[tuple[line, col: int]] =
  found.mapIt((it.finding.line, it.finding.col))

let
  varsConfig = lintConfig:
    sources = ["input.nim"]
    step "Globals":
      check globals:
        settings:
          forbidden = {vars}
  varsLetsConfig = lintConfig:
    sources = ["input.nim"]
    step "Globals":
      check globals:
        settings:
          forbidden = {vars, lets}
  letsConfig = lintConfig:
    sources = ["input.nim"]
    step "Globals":
      check globals:
        settings:
          forbidden = {lets}
  constsConfig = lintConfig:
    sources = ["input.nim"]
    step "Globals":
      check globals:
        settings:
          forbidden = {consts}
  allConfig = lintConfig:
    sources = ["input.nim"]
    step "Globals":
      check globals:
        settings:
          forbidden = {vars, lets, consts}
  emptyConfig = lintConfig:
    sources = ["input.nim"]
    step "Globals":
      check globals:
        settings:
          forbidden = {}

block categories:
  let fixture = fixtureDir / "categories.nim"
  doAssert locations(runFixture(varsConfig, fixture)) == @[(2, 4)]
  doAssert locations(runFixture(varsLetsConfig, fixture)) == @[(2, 4), (5, 4)]
  doAssert locations(runFixture(letsConfig, fixture)) == @[(5, 4)]
  doAssert locations(runFixture(constsConfig, fixture)) == @[(8, 6)]
  doAssert locations(runFixture(allConfig, fixture)) == @[(2, 4), (5, 4), (8, 6)]
  doAssert runFixture(emptyConfig, fixture).len == 0

block names_and_conditional_declarations:
  doAssert locations(runFixture(allConfig, fixtureDir / "names.nim")) ==
    @[(2, 4), (2, 7), (5, 10), (8, 10), (12, 6), (14, 6)]

block local_scopes:
  doAssert runFixture(allConfig, fixtureDir / "local_scopes.nim").len == 0

block default_message:
  let found = runFixture(varsConfig, fixtureDir / "message.nim")
  doAssert found.len == 1
  doAssert found[0].finding.msg ==
    "`counter` is declared at module scope. " &
    "Avoid global variables as they introduce implicit dependencies that are not " &
    "visible in function signatures, complicate testing, reduce readability, " &
    "increase code complexity, and hinder reusability by coupling functions to " &
    "external state."

block custom_message:
  let config = lintConfig:
    sources = ["input.nim"]
    step "Globals":
      check globals:
        settings:
          forbidden = {vars}
          findingMsg = "forbidden: $forbiddenDeclaration"
  let found = runFixture(config, fixtureDir / "message.nim")
  doAssert found.len == 1 and found[0].finding.msg == "forbidden: counter"

block documentation_fixture:
  let found = runFixture(allConfig, fixtureDir / "example.nim")
  doAssert found.mapIt(it.finding.line) == @[2, 6, 6, 9, 12, 15, 18, 23, 25]

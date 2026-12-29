import std/[assertions, os, sequtils]
import lint
import lint/evaluation
import lint/checks/chronicles

const fixtureDir = currentSourcePath().parentDir / "fixtures/fields"

proc runFixture(config: Config, fixture: string): seq[ReportedFinding] =
  var current = config
  current.sources = @[fixture]
  let outcome = evaluate(current)
  doAssert outcome.complete, $outcome
  doAssert outcome.report.fileReports.len == 1, $outcome
  outcome.report.fileReports[0].stepReports[0].findings

proc locations(found: seq[ReportedFinding]): seq[tuple[line, col: int]] =
  found.mapIt((it.finding.line, it.finding.col))

block finding_fields:
  let config = lintConfig:
    sources = ["input.nim"]
    step "Fields":
      check chronicles.fields:
        settings:
          minLength = 4
          exceptionAliases = ["x"]
          exceptionField = "failure"
          nameLengthFindingMsg = "$kind/$field/$minLength ($$)"
          exceptionFindingMsg = "$field -> $exceptionField ($$)"
  let fields = runFixture(config, fixtureDir / "templates.nim")
  doAssert fields.len == 3
  doAssert fields[0].finding.msg == "field/x/4 ($)"
  doAssert fields[1].finding.msg == "x -> failure ($)"
  doAssert fields[2].finding.msg == "bare field/y/4 ($)"

block field_policy:
  let defaultConfig = lintConfig:
    sources = ["input.nim"]
    step "Fields":
      check chronicles.fields:
        severity = hint
  let exampleFixture = fixtureDir / "example.nim"
  let defaultFields = locations(runFixture(defaultConfig, exampleFixture))
  doAssert defaultFields == @[(3, 35), (6, 20), (15, 16)], $defaultFields

  let exceptionsConfig = lintConfig:
    sources = ["input.nim"]
    step "Fields":
      check chronicles.fields:
        settings:
          exceptions = ["id", "ip", "x"]
          exceptionAliases = ["message"]
  doAssert locations(runFixture(exceptionsConfig, exampleFixture)) == @[(12, 47)]

  let descriptionAliasConfig = lintConfig:
    sources = ["input.nim"]
    step "Fields":
      check chronicles.fields:
        settings:
          exceptionAliases = ["description"]
  doAssert locations(runFixture(descriptionAliasConfig, exampleFixture)) ==
    @[(3, 35), (6, 20), (15, 16)]

  let noAliasesConfig = lintConfig:
    sources = ["input.nim"]
    step "Fields":
      check chronicles.fields:
        settings:
          exceptions = ["id", "ip", "x"]
          exceptionAliases = []
  doAssert runFixture(noAliasesConfig, exampleFixture).len == 0

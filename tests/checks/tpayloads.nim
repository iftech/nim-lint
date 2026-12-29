import std/[assertions, os, sequtils]
import lint
import lint/evaluation
import lint/checks/chronicles

const fixtureDir = currentSourcePath().parentDir / "fixtures/payloads"

proc runFixture(config: Config, fixture: string): seq[ReportedFinding] =
  var current = config
  current.sources = @[fixture]
  let outcome = evaluate(current)
  doAssert outcome.complete, $outcome
  doAssert outcome.report.fileReports.len == 1, $outcome
  outcome.report.fileReports[0].stepReports[0].findings

proc locations(found: seq[ReportedFinding]): seq[tuple[line, col: int]] =
  found.mapIt((it.finding.line, it.finding.col))

block payload_policy:
  let defaultConfig = lintConfig:
    sources = ["input.nim"]
    step "Payloads":
      check chronicles.payloads:
        severity = hint
  let exampleFixture = fixtureDir / "example.nim"
  doAssert runFixture(defaultConfig, exampleFixture).len == 0

  let elevatedConfig = lintConfig:
    sources = ["input.nim"]
    step "Payloads":
      check chronicles.payloads:
        settings:
          elevatedFields = ["message", "data"]
  doAssert locations(runFixture(elevatedConfig, exampleFixture)) == @[(9, 24)]

  let fatalConfig = lintConfig:
    sources = ["input.nim"]
    step "Payloads":
      check chronicles.payloads:
        settings:
          payloadFreeLevels = ["fatal"]
          elevatedFields = ["message", "data"]
  doAssert runFixture(fatalConfig, exampleFixture).len == 0

  let noElevatedConfig = lintConfig:
    sources = ["input.nim"]
    step "Payloads":
      check chronicles.payloads:
        settings:
          elevatedFields = []
  doAssert runFixture(noElevatedConfig, exampleFixture).len == 0

  let noLevelsConfig = lintConfig:
    sources = ["input.nim"]
    step "Payloads":
      check chronicles.payloads:
        settings:
          payloadFreeLevels = []
          elevatedFields = ["message", "data"]
  doAssert runFixture(noLevelsConfig, exampleFixture).len == 0

  let boundedConfig = lintConfig:
    sources = ["input.nim"]
    step "Payloads":
      check chronicles.payloads:
        settings:
          elevatedFields = ["data"]
  let boundedPayload = runFixture(boundedConfig, fixtureDir / "bounded.nim")
  doAssert boundedPayload.len == 1, $boundedPayload

  let ticketFixture = fixtureDir / "ticket.nim"
  doAssert runFixture(defaultConfig, ticketFixture).len == 0
  let ticketConfig = lintConfig:
    sources = ["input.nim"]
    step "Payloads":
      check chronicles.payloads:
        settings:
          payloadFreeLevels = ["fatal"]
          elevatedFields = ["ticket"]
          findingMsg = "$level/$field ($$)"
  let customized = runFixture(ticketConfig, ticketFixture)
  doAssert customized.len == 1
  doAssert customized[0].finding.line == 4
  doAssert customized[0].finding.msg == "fatal/ticket ($)"

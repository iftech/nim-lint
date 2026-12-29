import std/[assertions, os, sequtils]
import lint
import lint/evaluation
import lint/checks/chronicles

const fixtureDir = currentSourcePath().parentDir / "fixtures/messages"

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
  step "Messages":
    check chronicles.messages:
      severity = hint

block finding_message_templates:
  let config = lintConfig:
    sources = ["input.nim"]
    step "Messages":
      check chronicles.messages:
        settings:
          punctuationFindingMsg = "Punctuation"
          sentenceFindingMsg = "Limit $maxSentences ($$)"
  let messages = runFixture(config, fixtureDir / "templates.nim")
  doAssert messages.len == 2
  doAssert messages[0].finding.msg == "Punctuation"
  doAssert messages[1].finding.msg == "Limit 1 ($)"

block message_style:
  doAssert locations(runFixture(defaultConfig, fixtureDir / "example.nim")) ==
    @[(6, 5), (10, 5), (13, 5), (16, 5)]

  let exampleConfig = lintConfig:
    sources = ["input.nim"]
    step "Messages":
      check chronicles.messages:
        settings:
          allowedTrailingPunctuation = {'.'}
          maxSentences = 5
  doAssert locations(runFixture(exampleConfig, fixtureDir / "example.nim")) ==
    @[(13, 5), (16, 5)]

  doAssert runFixture(defaultConfig, fixtureDir / "empty.nim").len == 0

  let punctuationConfig = lintConfig:
    sources = ["input.nim"]
    step "Messages":
      check chronicles.messages:
        settings:
          allowedTrailingPunctuation = {'.'}
  doAssert locations(runFixture(punctuationConfig, fixtureDir / "punctuation.nim")) ==
    @[(3, 5)]

  let twoSentencesConfig = lintConfig:
    sources = ["input.nim"]
    step "Messages":
      check chronicles.messages:
        settings:
          allowedTrailingPunctuation = {'.'}
          maxSentences = 2
  doAssert runFixture(twoSentencesConfig, fixtureDir / "punctuation.nim").len == 0
  doAssert locations(runFixture(punctuationConfig, fixtureDir / "trailing.nim")) ==
    @[(2, 5)]

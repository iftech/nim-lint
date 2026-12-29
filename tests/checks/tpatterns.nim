import std/[assertions, os, sequtils]
import lint
import lint/evaluation
import lint/checks/patterns

const fixtureDir = currentSourcePath().parentDir / "fixtures/patterns"

proc runFixture(config: Config, fixture: string): seq[ReportedFinding] =
  var current = config
  current.sources = @[fixture]
  let outcome = evaluate(current)
  doAssert outcome.complete, $outcome
  doAssert outcome.report.fileReports.len == 1, $outcome
  outcome.report.fileReports[0].stepReports[0].findings

proc locations(found: seq[ReportedFinding]): seq[tuple[line, col: int]] =
  found.mapIt((it.finding.line, it.finding.col))

block matches_and_exceptions:
  let config = lintConfig:
    sources = ["input.nim"]
    step "Patterns":
      check patterns:
        settings:
          forbidden = @[r"bad\d*"]
          allowed = @["bad1"]
          includeComments = true
  doAssert locations(runFixture(config, fixtureDir / "matches.nim")) ==
    @[(2, 7), (2, 13), (4, 2)]

block raw_source_and_message_substitution:
  let config = lintConfig:
    sources = ["input.nim"]
    step "Patterns":
      check patterns:
        settings:
          forbidden = @["bad"]
          includeComments = true
          findingMsg = "$forbiddenMatch/$forbiddenPattern/$$"
  let found = runFixture(config, fixtureDir / "raw_source.nim")
  doAssert locations(found) == @[(2, 9), (2, 16)]
  doAssert found[0].finding.msg == "bad/bad/$"

block comment_lines:
  let defaultConfig = lintConfig:
    sources = ["input.nim"]
    step "Patterns":
      check patterns:
        settings:
          forbidden = @["bad"]
  doAssert locations(runFixture(defaultConfig, fixtureDir / "comment_lines.nim")) ==
    @[(6, 4), (6, 14)]

  let includeCommentsConfig = lintConfig:
    sources = ["input.nim"]
    step "Patterns":
      check patterns:
        settings:
          forbidden = @["bad"]
          includeComments = true
  doAssert locations(
    runFixture(includeCommentsConfig, fixtureDir / "comment_lines.nim")
  ) == @[(2, 2), (4, 3), (6, 4), (6, 14)]

block documentation_fixture:
  let config = lintConfig:
    sources = ["input.nim"]
    step "Patterns":
      check patterns:
        settings:
          forbidden = @[
            r"\bPeerId\.random\([^)]*\)",
            r"\.withTimeout\(\d+\.\w+\)",
            "regex fixture",
          ]
          allowed = @[r"PeerId\.random\(\s*(?:-?\d+)?\s*\)", "PeerId"]
  doAssert locations(runFixture(config, fixtureDir / "example.nim")) ==
    @[(11, 0), (11, 21), (14, 6), (14, 33), (21, 12)]

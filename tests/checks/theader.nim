import std/[assertions, os, sequtils]
import lint
import lint/evaluation
import lint/checks/header

const fixtureDir = currentSourcePath().parentDir / "fixtures/header"

proc runFixture(config: Config, fixture: string): seq[ReportedFinding] =
  var current = config
  current.sources = @[fixture]
  let outcome = evaluate(current)
  doAssert outcome.complete, $outcome
  doAssert outcome.report.fileReports.len == 1, $outcome
  outcome.report.fileReports[0].stepReports[0].findings

proc locations(found: seq[ReportedFinding]): seq[tuple[line, col: int]] =
  found.mapIt((it.finding.line, it.finding.col))

block prefix_and_newlines:
  let config = lintConfig:
    sources = ["input.nim"]
    step "Header":
      check header:
        settings:
          header = "# license\n"
  doAssert runFixture(config, fixtureDir / "license.nim").len == 0
  doAssert runFixture(config, fixtureDir / "license_crlf.nim").len == 0
  doAssert locations(runFixture(config, fixtureDir / "missing.nim")) == @[(1, 0)]

block custom_message:
  let config = lintConfig:
    sources = ["input.nim"]
    step "Header":
      check header:
        settings:
          header = "# required"
          findingMsg = "missing header"
  let found = runFixture(config, fixtureDir / "missing.nim")
  doAssert found.len == 1 and found[0].finding.msg == "missing header"

block documentation_fixture:
  let config = lintConfig:
    sources = ["input.nim"]
    step "Header":
      check header:
        settings:
          header = "# Copyright 2026 Example Authors\n# SPDX-License-Identifier: MIT\n"
  doAssert runFixture(config, fixtureDir / "configured.nim").len == 0
  doAssert locations(runFixture(config, fixtureDir / "missing.nim")) == @[(1, 0)]

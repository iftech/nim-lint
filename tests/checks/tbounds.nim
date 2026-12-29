import std/[assertions, os, sequtils, strutils]
import lint
import lint/evaluation
import lint/checks/chronicles/bounds

const fixture = currentSourcePath().parentDir / "fixtures/bounds.nim"

var config = lintConfig:
  sources = ["input.nim"]
  step "Payloads":
    semCheck bounds.bounds:
      severity = error
      settings:
        valueFindingMsg = "Value $field of type $type ($$)"
        collectionFindingMsg = "Collection $field of type $type ($$)"
config.sources = @[fixture]

block raw_payload_is_reported_but_formatters_and_bounds_are_accepted:
  let outcome = evaluate(config, semantic = true)
  doAssert outcome.complete and outcome.exitMode == ExitMode.emErrorsFound, $outcome
  doAssert outcome.events.allIt(it.kind != RunEventKind.diagnostic), $outcome.events
  let found = outcome.report.fileReports[0].stepReports[0].findings
  doAssert found.mapIt(it.finding.line) == @[14, 28, 31, 34], $found
  doAssert found[0].finding.line == 14 and found[0].finding.col == 26
  doAssert found[0].finding.msg == "Value payload of type Raw ($)"
  doAssert found[1].finding.msg == "Collection items of type seq[Raw] ($)"
  for item in found[1 .. 3]:
    doAssert item.finding.msg.startsWith("Collection items of type ")

block default_guidance:
  config = lintConfig:
    sources = ["input.nim"]
    step "Payloads":
      semCheck bounds.bounds:
        severity = error
  config.sources = @[fixture]
  let outcome = evaluate(config, semantic = true)
  doAssert outcome.complete and outcome.exitMode == ExitMode.emErrorsFound, $outcome
  let found = outcome.report.fileReports[0].stepReports[0].findings
  doAssert found.len == 4
  doAssert "chronicles.formatIt" in found[0].finding.msg
  doAssert ".len" notin found[0].finding.msg
  for item in found[1 .. 3]:
    doAssert "chronicles.formatIt" in item.finding.msg
    doAssert ".len" in item.finding.msg
    doAssert item.finding.msg.find("chronicles.formatIt") < item.finding.msg.find(
      ".len"
    )

block trusted_types:
  config = lintConfig:
    sources = ["input.nim"]
    step "Payloads":
      semCheck bounds.bounds:
        severity = error
        settings:
          ignoredTypes = ["bounds.Raw"]
  config.sources = @[fixture]
  let outcome = evaluate(config, semantic = true)
  doAssert outcome.complete and outcome.exitMode == ExitMode.emErrorsFound, $outcome
  let found = outcome.report.fileReports[0].stepReports[0].findings
  doAssert found.mapIt(it.finding.line) == @[28, 31, 34], $found

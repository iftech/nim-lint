import std/[assertions, os, sequtils]
import lint
import lint/evaluation
import lint/checks/chronicles/bounds

const fixture = currentSourcePath().parentDir / "src/payloads.nim"

var config = lintConfig:
  sources = ["input.nim"]
  step "Payloads":
    semCheck bounds.bounds:
      severity = error
      settings:
        findingMsg = "Bound $field of type $type ($$)"
config.sources = @[fixture]

block raw_payload_is_reported_but_formatters_and_bounds_are_accepted:
  let outcome = evaluate(config, semantic = true)
  doAssert outcome.complete and outcome.exitMode == ExitMode.emErrorsFound, $outcome
  doAssert outcome.events.allIt(it.kind != RunEventKind.diagnostic), $outcome.events
  let found = outcome.report.fileReports[0].stepReports[0].findings
  doAssert found.len == 1, $found
  doAssert found[0].finding.line == 12 and found[0].finding.col == 26
  doAssert found[0].finding.msg == "Bound payload of type Raw ($)"

block trusted_types:
  config = lintConfig:
    sources = ["input.nim"]
    step "Payloads":
      semCheck bounds.bounds:
        severity = error
        settings:
          ignoredTypes = ["payloads.Raw"]
  config.sources = @[fixture]
  let outcome = evaluate(config, semantic = true)
  doAssert outcome.complete and outcome.exitMode == ExitMode.emClean, $outcome

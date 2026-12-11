{.define: lintDebugSemantic.}

import std/[assertions, os, tempfiles, sequtils]
when defined(windows):
  import std/osproc
import lint
import lint/evaluation
import linters/stringifylinter

proc evaluateSemantic(config: Config): RunResult =
  # The embedded compiler can terminate the process before assertions run.
  evaluate(config, semantic = true, onEvent = proc(event: RunEvent) {.gcsafe.} =
    if event.kind in {RunEventKind.analyzing, RunEventKind.diagnostic}:
      stderr.writeLine($event)
      stderr.flushFile()
  )

when defined(windows):
  if paramCount() == 0:
    # Nim's `-r` reports only failure, hiding native Windows exception codes.
    let child = execCmdEx(quoteShell(getAppFilename()) & " --child")
    stdout.write(child.output)
    stdout.flushFile()
    doAssert child.exitCode == 0,
      "semantic subprocess exit code: " & $child.exitCode
    quit(0)

let directory = createTempDir("lint-semantic-", "")
let previous = getCurrentDir()
setCurrentDir(directory)
try:
  writeFile("input.nims", "switch(\"path\", \"$nim\")\n")
  writeFile("input.nim", """import compiler/ast
static: doAssert PNode(nil).isNil
type
  Missing = object
  Safe = object
proc `$`(x: Safe): string = "safe"
""")
  let config = lintConfig:
    sources = ["input.nim"]
    step "Semantic":
      semCheck customDollar:
        severity = error
  block resolved_symbols:
    let outcome = evaluateSemantic(config)
    doAssert outcome.complete and outcome.exitMode == ExitMode.emErrorsFound,
      $outcome
    let findings = outcome.report.fileReports[0].stepReports[0].findings
    doAssert findings.len == 1 and findings[0].finding.line == 4, $outcome
    doAssert outcome.events.allIt(it.kind != RunEventKind.diagnostic), $outcome.events
  block partial_tree_and_later_files:
    writeFile("input.nim", "type Missing = object\nlet invalid: int = \"wrong\"\n")
    writeFile("later.nim", "type Later = object\n")
    var both = config
    both.sources.add("later.nim")
    let outcome = evaluateSemantic(both)
    doAssert outcome.report.fileReports.len == 2, $outcome
    doAssert outcome.report.fileReports.allIt(it.stepReports[0].findings.len == 1),
      $outcome
    doAssert outcome.events.anyIt(it.kind == RunEventKind.diagnostic and it.line == 2),
      $outcome.events
finally:
  setCurrentDir(previous)
  removeDir(directory)

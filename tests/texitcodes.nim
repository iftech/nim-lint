import std/[assertions, os, osproc, strutils, tempfiles, json]

const testsDir = currentSourcePath().parentDir
let directory = createTempDir("lint-cli-", "", testsDir)
try:
  writeFile(directory / "input.nim", "var counter = 0\n")
  writeFile(directory / "input.nims", "discard\n")
  writeFile(directory / "config.nim", """import lint
import lint/checks/header
import lint/checks/patterns
import lint/checks/globals
import compiler/ast
type Settings = object
proc semantic(source: string, ast, typed: PNode, settings: Settings): seq[Finding] = @[]
let typed = initCheck(semantic)
runLint:
  sources = ["input.nim"]
  step "Stock":
    check header:
      severity = hint
    check patterns:
      severity = hint
    check globals:
      severity = error
  step "Semantic":
    semCheck typed:
      severity = hint
""")
  let (build, code) = execCmdEx("nim c --hints:off config.nim", workingDir = directory)
  doAssert code == 0, build
  proc run(args: string): tuple[output: string, exitCode: int] =
    execCmdEx(quoteShell(directory / "config") & " " & args, workingDir = directory)

  block adapters:
    let (output, exitCode) = run("--github-annotations --report:report.jsonl")
    doAssert exitCode == 1 and "::error " in output
    let records = readFile(directory / "report.jsonl").strip().splitLines()
    doAssert parseJson(records[0])["check"].getStr == "globals"
    doAssert parseJson(records[^1])["exitCode"].getInt == exitCode
    doAssert run("--help").exitCode == 0
    doAssert run("--unknown").exitCode == 1
    writeFile(directory / "input.nim", "discard\n")
    doAssert run("").exitCode == 0

  block compiler_termination:
    for script in ["quit(1)\n", "switch(\"errorMax\", \"1\")\nswitch(\"invalidSemanticOption\", \"\")\n"]:
      writeFile(directory / "input.nims", script)
      doAssert run("--semantic --report:report.jsonl").exitCode == 1
      doAssert readFile(directory / "report.jsonl") == ""
finally:
  removeDir(directory)

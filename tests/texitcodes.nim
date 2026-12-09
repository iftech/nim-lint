import std/[unittest, os, osproc, strutils]

const
  config = "linter.nim"
  linterExecutable = config.splitFile().name
  testsDir = currentSourcePath().parentDir
  fixturesDir = testsDir / "failures"

proc compileLinter() =
  let (output, exitCode) =
    execCmdEx("nim c -d:release $#" % config, workingDir = testsDir)
  if exitCode != 0:
    echo output
    quit(exitCode)

proc runLinter(targets: string): tuple[output: string, exitCode: int] =
  let command = "$# $#" % [quoteShell(findExe(testsDir / linterExecutable)), targets]
  result = execCmdEx(command, workingDir = fixturesDir)
  result.output = result.output.replace("\r\n", "\n")

suite "Exit codes":
  compileLinter()

  test "Invalid source file":
    let (_, exitCode) = runLinter("src/invalid.nim")
    check exitCode == 2

  test "Missing source file":
    let (_, exitCode) = runLinter("src/missing.nim")
    check exitCode == 3

  test "Bug in check":
    let (_, exitCode) = runLinter("src/zbug.nim")
    check exitCode == 4

  test "Completed file reports survive a later non-CatchableError in a check":
    let (output, exitCode) =
      runLinter("--github-annotations src/header.nim src/main.nim src/zbug2.nim")
    check exitCode == 4
    check "header.nim    OK" in output
    check "main.nim    hints: 3, errors: 1" in output
    check "variable `a` is shorter than 3 characters" in output
    check "::error file=" in output
    check output.find("header.nim    OK") < output.find("main.nim    hints:")
    check output.find("main.nim    hints:") < output.find("check error:")
    check "There is a bug in this check" in output
    check "---" notin output

  removeFile(findExe(testsDir / linterExecutable))

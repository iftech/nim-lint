import std/[assertions, os, osproc, strutils, json]

const
  repoRoot = currentSourcePath().parentDir.parentDir
  fixtureDir = currentSourcePath().parentDir / "fixtures/cli"
  exeExt = when defined(windows): ".exe" else: ""

let
  configFixture = fixtureDir / "config.nim"
  projectDir = fixtureDir / "project"
  cleanDir = fixtureDir / "clean"
  quitDir = fixtureDir / "termination-quit"
  optionDir = fixtureDir / "termination-option"
  binaryPath = getTempDir() / ("nim-lint-texitcodes-config" & exeExt)
  reportPath = getTempDir() / "nim-lint-texitcodes-report.jsonl"

if fileExists(binaryPath):
  removeFile(binaryPath)
if fileExists(reportPath):
  removeFile(reportPath)

try:
  let (build, code) = execCmdEx(
    "nim c --hints:off --out:" & quoteShell(binaryPath) & " " &
      quoteShell(configFixture),
    workingDir = repoRoot,
  )
  doAssert code == 0, build
  proc run(workingDir, args: string): tuple[output: string, exitCode: int] =
    execCmdEx(quoteShell(binaryPath) & " " & args, workingDir = workingDir)

  block adapters:
    let (output, exitCode) = run(
      projectDir, "--github-annotations --report:" & quoteShell(reportPath)
    )
    doAssert exitCode == 1 and "::error " in output
    let records = readFile(reportPath).strip().splitLines()
    doAssert parseJson(records[0])["check"].getStr == "globals"
    doAssert parseJson(records[^1])["exitCode"].getInt == exitCode
    doAssert run(projectDir, "--help").exitCode == 0
    doAssert run(projectDir, "--unknown").exitCode == 1
    doAssert run(cleanDir, "").exitCode == 0

  block compiler_termination:
    for workingDir in [quitDir, optionDir]:
      doAssert run(
        workingDir, "--semantic --report:" & quoteShell(reportPath)
      ).exitCode == 1
      doAssert readFile(reportPath) == ""
finally:
  if fileExists(binaryPath):
    removeFile(binaryPath)
  if fileExists(reportPath):
    removeFile(reportPath)

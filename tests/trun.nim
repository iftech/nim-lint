import std/[unittest, os, osproc, strutils, sequtils, tempfiles, json]

const
  config = "linter.nim"
  linterExecutable = config.splitFile().name
  testsDir = currentSourcePath().parentDir

proc compileLinter(): string =
  let (output, exitCode) =
    execCmdEx("nim c -d:release $#" % config, workingDir = testsDir)
  if exitCode != 0:
    echo output
    quit(exitCode)
  output

proc runLinter(targets = ""): tuple[output: string, exitCode: int] =
  let command = "$# $#" % [findExe(testsDir / linterExecutable), targets]
  result = execCmdEx(command, workingDir = testsDir)
  result.output = result.output.replace("\r\n", "\n").replace('\\', '/')
  check "hints: 0" notin result.output
  check "errors: 0" notin result.output

proc removeLinterExecutable() =
  removeFile(findExe(testsDir / linterExecutable))

suite "Run options":
  let compilationOutput = compileLinter()

  test "Invalid options fail while explicit help succeeds":
    for args in ["--unknown-option", "--report", "--format=github"]:
      let (output, exitCode) = runLinter(args)
      check exitCode == 1
      check "Usage:" in output
      check "---" notin output
    let (output, exitCode) = runLinter("--help")
    check exitCode == 0
    check "Usage:" in output

  test "JSONL reports contain filtered findings and a final summary":
    let reportPath = testsDir / "report.jsonl"
    try:
      let (output, exitCode) = runLinter("--report:report.jsonl src/main.nim:9")
      check exitCode == 0
      check "src/main.nim    hints: 1 (" in output
      let records = readFile(reportPath).strip().splitLines().mapIt(parseJson(it))
      check records.len == 2
      check records[0]["type"].getStr == "finding"
      check records[0]["line"].getInt == 9
      check records[0]["column"].getInt == 3
      check records[0]["message"].getStr == "variable `a` is shorter than 3 characters"
      let summary = records[1]
      check summary["type"].getStr == "summary"
      check summary["complete"].getBool
      check summary["hints"].getInt == 1
      check summary["errors"].getInt == 0
      check summary["checksRun"].getInt == 5
      check summary["checksSkipped"].getInt == 2
      check summary["elapsedMs"].getInt >= 0
      check "microsecond" notin summary["elapsed"].getStr
      check "nanosecond" notin summary["elapsed"].getStr
      if summary["elapsedMs"].getInt == 0:
        check summary["elapsed"].getStr == "<1 millisecond"
      check output.endsWith("total time: " & summary["elapsed"].getStr & "\n")
    finally:
      removeFile(reportPath)

  test "Project sources run ordinary checks, including legacy checks":
    check compilationOutput.splitLines().anyIt(
      "Warning:" in it and "addCheck is deprecated" in it and
        "proc(source: string, ast: PNode, settings: S)" in it
    )
    let (output, exitCode) = runLinter("src/main.nim src/stringify.nim src/skip")
    check exitCode == 1
    check "variable `a` is shorter than 3 characters" in output
    check "variable `b` is shorter than 3 characters" in output
    check "constant `invalid` should start with `k`" in output
    check "src/main.nim    hints: 3, errors: 1" in output
    check output.find("src/main.nim    hints:") < output.find("[Check naming]")
    check "::error" notin output
    check "::warning" notin output
    check "---\nhints: 5, errors: 1\n" in output
    check output.count("warning: semantic checks skipped") == 1
    check "customDollar" in output
    check "pass --semantic" in output
    check "has no custom `$` overload" notin output

  test "Header check accepts the configured prefix and reports missing headers":
    let (validOutput, validCode) = runLinter("src/header.nim")
    check validCode == 0
    check "missing or incorrect license header" notin validOutput
    check "src/header.nim    OK (" in validOutput
    let fileSummary =
      validOutput.splitLines().filterIt(it.startsWith("src/header.nim"))[0]
    check fileSummary.endsWith(")")
    check ("second" in fileSummary or "<1 millisecond" in fileSummary)
    check "microsecond" notin fileSummary
    check "nanosecond" notin fileSummary
    check "::warning" notin validOutput
    check "::error" notin validOutput
    check "---\nno findings\n" &
      "files checked: 1, checks run: 6, checks skipped: 1, incomplete files: 0\n" in
      validOutput

    let (output, exitCode) = runLinter("src/ignores/naming.nim")
    check exitCode == 0
    check "[header][hint]" in output
    check ":1:0] missing or incorrect license header" in output
    check "hints: 2" in output

  test "Regex patterns report forbidden matches and exclude whole allowed matches":
    let (output, exitCode) = runLinter("src/patterns.nim")
    check exitCode == 1
    check output.count("[patterns][error]") == 7
    check ":1:2] Forbidden: regex fixture (pattern: regex fixture)" in output
    check ":4:0] Forbidden: PeerId.random(seed) (pattern: " in output
    check ":4:21] Forbidden: PeerId.random(42 + 1) (pattern: " in output
    check ":5:6] Forbidden: .withTimeout(1.sec) (pattern: " in output
    check ":5:33] Forbidden: .withTimeout(25.milliseconds) (pattern: " in output
    check ":6:7] Forbidden: PeerId.random(comment) (pattern: " in output
    check ":7:12] Forbidden: PeerId.random(string) (pattern: " in output
    check "Forbidden: PeerId.random() " notin output
    check "Forbidden: PeerId.random(42) " notin output
    check "Forbidden: PeerId.random(-7) " notin output
    check "hints: 2, errors: 7" in output

  test "Globals reports module-scope declarations and ignores routine locals":
    let (output, exitCode) = runLinter("src/globals.nim")
    check exitCode == 0
    check output.count("[globals][hint]") == 9
    check ":1:4] `counter` is declared at module scope." in output
    check ":3:2] `first` is declared at module scope." in output
    check ":3:9] `second` is declared at module scope." in output
    check ":4:12] `exported` is declared at module scope." in output
    check ":5:13] `threaded` is declared at module scope." in output
    check ":6:4] `limit` is declared at module scope." in output
    check ":7:6] `name` is declared at module scope." in output
    check ":10:6] `conditional` is declared at module scope." in output
    check ":12:6] `conditional` is declared at module scope." in output
    check "`localVar`" notin output
    check "`localLet`" notin output
    check "`localConst`" notin output
    check "`templateVar`" notin output

  test "Targets outside configured sources are skipped before parsing":
    let directory = createTempDir("lint-outside-", "")
    let target = directory / "invalid.nim"
    try:
      writeFile(target, "this is not valid Nim @@@\n")
      let (output, exitCode) = runLinter("--semantic --verbose " & quoteShell(target))
      check exitCode == 0
      check "Skipped: " & target.replace('\\', '/') & " (outside configured sources)" in
        output
      check "Checking:" notin output
      check "Semantic analysis:" notin output
      check "parse error" notin output
      check "hints: 0" notin output
      check "errors: 0" notin output
    finally:
      removeDir(directory)

  test "Discovery selects only Nim sources, including shell-expanded targets":
    let (output, exitCode) = runLinter(
      "--verbose src/ignores src/ignores/* " & quoteShell("src/skip2/comment*.nim")
    )
    check exitCode == 0
    check "variable `y` is shorter than 3 characters" in output
    check "src/skip2/comments.nim:5:4] unfinished comment: TODO" in output
    check "hints: 7" in output
    check "constant `invalid`" notin output
    check "not_source.nims" notin output
    check output.count("Checking: src/ignores/naming.nim") == 1

  test "Repeated file targets apply line ranges":
    block findingInsideRange:
      let (output, exitCode) =
        runLinter("src/ignores/naming.nim src/ignores/naming.nim:1-2")
      check exitCode == 0
      check "variable `y` is shorter than 3 characters" in output
      check "hints: 2" in output

    block findingOutsideRange:
      let (output, exitCode) = runLinter("./src/ignores/naming.nim:2")
      check exitCode == 0
      check "variable `y`" notin output
      check "hints: 0" notin output
      check "errors: 0" notin output

  test "Ignores skip invalid files but leave applicable steps running":
    let ignored = testsDir / "src" / "ignores" / "ignored.nim"
    let (rawOutput, exitCode) = execCmdEx(
      quoteShell(findExe(testsDir / linterExecutable)) &
        " --semantic --github-annotations " & quoteShell(ignored) &
        " src/ignores/all_steps_ignored.nim src/ignores/partial.nim",
      workingDir = testsDir,
      options = {poUsePath},
    )
    let output = rawOutput.replace('\\', '/')
    check exitCode == 0
    check "Skipped: " & ignored.replace('\\', '/') & " (ignored by config)" in output
    check "Skipped: src/ignores/all_steps_ignored.nim (no applicable steps)" in output
    check "Skipped: src/ignores/partial.nim" notin output
    check "Skipped step:" notin output
    check "::warning file=src/ignores/partial.nim,line=1,col=3," in output
    check "[todoComments][hint]" in output
    check "src/ignores/partial.nim    hints: 2 (" in output
    check "unfinished comment: TODO" in output
    check "variable `z`" notin output
    check "::error" notin output

  test "Default runs report fully ignored files only when verbose":
    for args in ["", "--verbose"]:
      let (output, exitCode) = runLinter(args)
      check exitCode == 1
      check "check error:" notin output
      check "parse error:" notin output
      check "src/header.nim    OK" in output
      check "---\nhints:" in output
      check "\e[" notin output
      check ("(ignored by config)" in output) == (args != "")
      check ("(no applicable steps)" in output) == (args != "")

  test "Verbose explains ignored steps and avoids unnecessary semantic analysis":
    let (output, exitCode) = runLinter(
      "--semantic --verbose src/ignores/all_steps_ignored.nim src/ignores/partial.nim"
    )
    check exitCode == 0
    check output.count("Skipped step:") == 7
    check "Skipped step: [Check naming] src/ignores/partial.nim (ignored)" in output
    check "Skipped step: [Check string representations] src/ignores/partial.nim (ignored)" in
      output
    check "Skipped: src/ignores/all_steps_ignored.nim (no applicable steps)" in output
    check "Checking: src/ignores/all_steps_ignored.nim" notin output
    check "Checking: src/ignores/partial.nim" in output
    check "Semantic analysis:" notin output
    check "hints: 2" in output

  test "Source comments preserve positions and suppression without verbose progress":
    let (output, exitCode) = runLinter("src/skip2/comments.nim")
    check exitCode == 0
    check "[Check comments][todoComments][hint]" in output
    check ":1:2] unfinished comment: TODO" in output
    check ":5:4] unfinished comment: TODO" in output
    check "hints: 3" in output
    check ":3:" notin output
    check ":4:" notin output
    check "Checking:" notin output
    check "Semantic analysis:" notin output

  test "Semantic run requires custom string representations":
    let (output, exitCode) =
      runLinter("--semantic src/main.nim src/stringify.nim src/skip")
    check exitCode == 1
    check "type `Account` has no custom `$` overload" in output
    check "type `AccountId` has no custom `$` overload" in output
    check "type `SafeAccount` has no custom `$` overload" notin output
    check "type `SafeId` has no custom `$` overload" notin output
    check "type `GenericBox` has no custom `$` overload" notin output
    check "[Check string representations][customDollar][error]" in output
    check "hints: 5, errors: 3" in output
    check "type mismatch" notin output
    check "[Conf]" notin output
    check "compiler warnings are not lint findings" notin output
    check "implemented in the vmops" notin output

  test "Verbose semantic progress precedes checking and findings":
    let target = "src/skip2/comments.nim"
    let (output, exitCode) = runLinter("-s -v " & target)
    check exitCode == 0
    check output.count("Semantic analysis: " & target) == 1
    check output.count("Checking: " & target) == 1
    check output.find("Semantic analysis:") < output.find("Checking:")
    check output.find("Checking:") < output.find("hints:")
    check "semantic checks skipped" notin output
    check "hints: 3" in output

  test "Semantic configuration resolves the Nim installation prefix":
    let directory = createTempDir("lint-nim-prefix-", "", testsDir / "src")
    let target = directory / "input.nim"
    try:
      writeFile(directory / "input.nims", "switch(\"path\", \"$nim\")\n")
      writeFile(
        target,
        """import std/[compilesettings, os]
import compiler/ast
static:
  doAssert PNode(nil).isNil
  var foundPrefix = false
  for path in querySettingSeq(searchPaths):
    if normalizedPath(path) == normalizedPath(querySetting(libPath).parentDir):
      foundPrefix = true
  doAssert foundPrefix, "$nim must refer to the Nim installation"
""",
      )
      let (output, exitCode) = runLinter("--semantic --verbose " & quoteShell(target))
      check exitCode == 0
      check "Semantic analysis: " & target.replace('\\', '/') in output
      check "warning:" notin output
    finally:
      removeDir(directory)

  test "Semantic configuration termination keeps diagnostics and target context":
    let directory = createTempDir("lint-semantic-", "", testsDir / "src")
    let target = directory / "input.nim"
    try:
      writeFile(target, "discard\n")
      for script in [
        "quit(1)\n",
        "switch(\"errorMax\", \"1\")\nswitch(\"invalidSemanticOption\", \"\")\n",
      ]:
        writeFile(directory / "config.nims", script)
        let reportPath = directory / "report.jsonl"
        let (output, exitCode) = runLinter(
          "--semantic --verbose --github-annotations " &
            quoteShell("--report:" & reportPath) & " " & quoteShell(target)
        )
        check readFile(reportPath) == ""
        check exitCode == 1
        check output.count("Semantic analysis: " & target.replace('\\', '/')) == 1
        if "invalidSemanticOption" in script:
          check output.count("invalidSemanticOption") == 1
          check "config.nims:" in output
          check "warning:" in output
    finally:
      removeDir(directory)

  test "GitHub annotations supplement readable findings and per-file totals":
    let (output, exitCode) =
      runLinter("--semantic --github-annotations src/stringify.nim:11")
    check exitCode == 1
    check "::error file=" in output
    check ",line=11," in output
    check "[customDollar][error]" in output
    check "src/stringify.nim    errors: 1 (" in output
    check "---\nerrors: 1\n" &
      "files checked: 1, checks run: 7, checks skipped: 0, incomplete files: 0\n" in
      output
    check "type `Account` has no custom `$` overload" in output
    check "type `AccountId` has no custom `$` overload" notin output

  test "Partial typed trees and later files are still checked":
    let (output, exitCode) =
      runLinter("--semantic src/skip2/broken_stringify.nim src/stringify.nim")
    check exitCode == 1
    check output.count("type mismatch") == 1
    check "broken_stringify.nim:4:" in output
    check "type `BeforeError` has no custom `$` overload" in output
    check "type `AfterError` has no custom `$` overload" in output
    check "type `IgnoredType` has no custom `$` overload" notin output
    check "hints: 2, errors: 4" in output

  test "Compiler diagnostics bypass finding filters without failing the run":
    let (output, exitCode) =
      runLinter("--semantic --github-annotations src/skip2/broken_stringify.nim:7")
    check exitCode == 0
    check "warning:" in output
    check "type mismatch" in output
    check "broken_stringify.nim:4:" in output
    check "Semantic analysis:" notin output
    check "Checking:" notin output
    check "has no custom `$` overload" notin output
    check "::error" notin output

  removeLinterExecutable()

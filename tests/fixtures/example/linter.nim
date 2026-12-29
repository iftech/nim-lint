import lint
import lint/checks
import lint/checks/chronicles

import linters/namelinter
import linters/commentlinter
import linters/stringifylinter

runLint:
#ANCHOR: globalConfig
  sources = ["./src"]
  ignoredPatterns = ["./src/skip/skipped.nim", "./src/ignores/ignored.nim"]
#ANCHOR_END: globalConfig

#ANCHOR: stepConfig
  step "Check naming":
    ignoredPatterns = [
      "./src/skip/skipped2.nim", "./src/ignores/partial.nim",
      "./src/ignores/all_steps_ignored.nim",
    ]
    check varNames:
      severity = hint
      settings:
        minLength = 3
        maxLength = 12
    check constNames:
      severity = error
      settings:
        prefix = "k"
#ANCHOR_END: stepConfig
  step "Check comments":
    ignoredPatterns = ["./src/ignores/all_steps_ignored.nim"]
    check todoComments:
      severity = hint
#ANCHOR: todoCheck
    check todo:
      severity = error
#ANCHOR_END: todoCheck
#ANCHOR: headerCheck
    check header:
      severity = hint
      settings:
        header = """# Copyright 2026 Example Authors
# SPDX-License-Identifier: MIT
"""
        findingMsg = "missing or incorrect license header"
#ANCHOR_END: headerCheck
#ANCHOR: patternsCheck
    check patterns:
      severity = error
      settings:
        forbidden =
          [r"\bPeerId\.random\([^)]*\)", r"\.withTimeout\(\d+\.\w+\)", "regex fixture"]
        allowed = [r"PeerId\.random\(\s*(?:-?\d+)?\s*\)", "PeerId"]
        findingMsg = "Forbidden: $forbiddenMatch (pattern: $forbiddenPattern)"
#ANCHOR_END: patternsCheck
  step "Check globals":
    ignoredPatterns = ["./src/main.nim", "./src/ignores/*", "./src/skip*/*"]
#ANCHOR: globalsCheck
    check globals:
      severity = hint
      settings:
        forbidden = {vars, lets, consts}
#ANCHOR_END: globalsCheck
  step "Check implicit result usage":
#ANCHOR: resultCheck
    check result:
      severity = hint
#ANCHOR_END: resultCheck
  step "Check silenced exceptions":
#ANCHOR: silentExceptionsCheck
    check silentExceptions:
      severity = error
#ANCHOR_END: silentExceptionsCheck
  step "Check Chronicles logging":
#ANCHOR: chroniclesChecks
#ANCHOR: chroniclesMessagesCheck
    check chronicles.messages:
      severity = hint
      settings:
        allowedTrailingPunctuation = {'.'}
        maxSentences = 5
#ANCHOR_END: chroniclesMessagesCheck
#ANCHOR: chroniclesFieldsCheck
    check chronicles.fields:
      severity = error
      settings:
        minLength = 3
        exceptions = ["id", "ip"]
        exceptionAliases = ["description", "error", "message", "msg"]
#ANCHOR_END: chroniclesFieldsCheck
#ANCHOR: chroniclesPayloadsCheck
    check chronicles.payloads:
      severity = hint
      settings:
        payloadFreeLevels = ["warn", "error"]
        elevatedFields = ["payload", "data", "rpcMsg", "certificate", "ticket"]
#ANCHOR_END: chroniclesPayloadsCheck
#ANCHOR: chroniclesBoundsCheck
    semCheck chronicles.bounds:
      severity = error
#ANCHOR_END: chroniclesBoundsCheck
#ANCHOR_END: chroniclesChecks
  step "Check string representations":
    ignoredPatterns =
      ["./src/ignores/partial.nim", "./src/ignores/all_steps_ignored.nim"]
    semCheck customDollar:
      severity = error

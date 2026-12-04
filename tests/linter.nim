import lint
import lint/checks

import namelinter
import commentlinter
import stringifylinter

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

  step "Check string representations":
    ignoredPatterns =
      ["./src/ignores/partial.nim", "./src/ignores/all_steps_ignored.nim"]
    semCheck customDollar:
      severity = error

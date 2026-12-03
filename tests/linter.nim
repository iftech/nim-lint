import lint

import namelinter
import commentlinter
import stringifylinter

runLint:
  #ANCHOR: globalConfig
  sources = ["./src/*.nim", "./src/skip"]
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

  step "Check string representations":
    ignoredPatterns =
      ["./src/ignores/partial.nim", "./src/ignores/all_steps_ignored.nim"]
    semCheck customDollar:
      severity = error

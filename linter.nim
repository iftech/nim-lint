import lint
import lint/checks

import tools/stylelinter

runLint:
  sources = ["src/", "tools/", "linter.nim"]
  ignoredPatterns = ["nimbledeps/**/*"]

  step "Code style":
    check redundantResult:
      severity = hint
    check lenCalls:
      severity = hint
    check exportDocs:
      severity = hint
    check callParentheses:
      severity = hint
      settings:
        exceptions = ["inc", "dec", "close", "echo"]
    check patterns:
      severity = hint
      settings:
        forbidden = ["&\"", "\\bfmt\""]
        findingMsg =
          "Do not use `&` or `fmt` from `strformat`. Use `%` from `strutils` instead."
    check globals:
      severity = error

  step "License header":
    ignoredPatterns = ["./tools/**/", "linter.nim"]
    check header:
      severity = error
      settings:
        header = """# Copyright 2026 Status Research & Development GmbH
# Licensed under either of
#
#  * Apache License, version 2.0, ([LICENSE-APACHE](LICENSE-APACHE) or http://www.apache.org/licenses/LICENSE-2.0)
#  * MIT license ([LICENSE-MIT](LICENSE-MIT) or http://opensource.org/licenses/MIT)
#
# at your option. This file may not be copied, modified, or distributed except according to those terms."""

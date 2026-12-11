# Copyright 2026 Status Research & Development GmbH
# Licensed under either of
#
#  * Apache License, version 2.0, ([LICENSE-APACHE](LICENSE-APACHE) or http://www.apache.org/licenses/LICENSE-2.0)
#  * MIT license ([LICENSE-MIT](LICENSE-MIT) or http://opensource.org/licenses/MIT)
#
# at your option. This file may not be copied, modified, or distributed except according to those terms.

## Stock checks shipped with Lint.

import ../lint

import ./checks/header as header_check
import ./checks/patterns as patterns_check
import ./checks/globals as globals_check

export header_check.HeaderSettings
export patterns_check.PatternsSettings
export globals_check.ForbiddenCategory, globals_check.GlobalsSettings

let
  linter = Linter()
  header* = linter.addCheck(header_check.runHeader)
    ## Check that a file starts with the given header.
  patterns* = linter.addCheck(patterns_check.runPatterns)
    ## Check that a file doesn't contain forbidden regex patterns.
  globals* = linter.addCheck(globals_check.runGlobals)
    ## Check that a file declares no module-scope variables, lets, or consts.

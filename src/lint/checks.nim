# Copyright 2026 Status Research & Development GmbH
# Licensed under either of
#
#  * Apache License, version 2.0, ([LICENSE-APACHE](LICENSE-APACHE) or http://www.apache.org/licenses/LICENSE-2.0)
#  * MIT license ([LICENSE-MIT](LICENSE-MIT) or http://opensource.org/licenses/MIT)
#
# at your option. This file may not be copied, modified, or distributed except according to those terms.

## Stock checks shipped with Lint.

import ./checks/header as headerChecks
import ./checks/patterns as patternChecks
import ./checks/globals as globalChecks
import ./checks/todo as todoChecks
import ./checks/result as resultChecks
import ./checks/silent_exceptions as silentExceptionChecks

export headerChecks, patternChecks, globalChecks, todoChecks, resultChecks,
  silentExceptionChecks

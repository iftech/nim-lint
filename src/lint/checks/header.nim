# Copyright 2026 Status Research & Development GmbH
# Licensed under either of
#
#  * Apache License, version 2.0, ([LICENSE-APACHE](LICENSE-APACHE) or http://www.apache.org/licenses/LICENSE-2.0)
#  * MIT license ([LICENSE-MIT](LICENSE-MIT) or http://opensource.org/licenses/MIT)
#
# at your option. This file may not be copied, modified, or distributed except according to those terms.

## Implementation of `header` stock check for Lint.

import compiler/ast
import std/strutils
import ../../lint

type HeaderSettings* = object ## Settings for the `header` check.
  header*: string
  findingMsg* = "Missing or incorrect header."

func runHeader*(source: string, ast: PNode, settings: HeaderSettings): seq[Finding] =
  ## Run `header` check.

  if not source.replace("\r\n", "\n").startsWith(settings.header.replace("\r\n", "\n")):
    return @[Finding(line: 1, col: 0, msg: settings.findingMsg)]

let header* = Linter().addCheck(runHeader)
  ## Check that a file starts with the given header.

# Copyright 2026 Status Research & Development GmbH
# Licensed under either of
#
#  * Apache License, version 2.0, ([LICENSE-APACHE](LICENSE-APACHE) or http://www.apache.org/licenses/LICENSE-2.0)
#  * MIT license ([LICENSE-MIT](LICENSE-MIT) or http://opensource.org/licenses/MIT)
#
# at your option. This file may not be copied, modified, or distributed except according to those terms.

## License header linter.
## Require a configured license header at the start of a source file.

import std/strutils
import compiler/ast
import lint

type HeaderSettings* = object ## Settings for the `header`_ check.
  header*: string
  findingMsg* = "missing or incorrect header"

func runHeader(
    source: string, ast: PNode, settings: HeaderSettings
): seq[Finding] =
  if not source.startsWith(settings.header):
    return @[Finding(line: 1, col: 0, msg: settings.findingMsg)]

let
  linter = Linter()
  header* = linter.addCheck(runHeader)
    ## Check that a file starts with the given header.


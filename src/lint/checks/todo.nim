# Copyright 2026 Status Research & Development GmbH
# Licensed under either of
#
#  * Apache License, version 2.0, ([LICENSE-APACHE](LICENSE-APACHE) or http://www.apache.org/licenses/LICENSE-2.0)
#  * MIT license ([LICENSE-MIT](LICENSE-MIT) or http://opensource.org/licenses/MIT)
#
# at your option. This file may not be copied, modified, or distributed except according to those terms.

## Validate TODO line comments.

import std/[strutils, enumerate]
import regex
import compiler/ast
import ../../lint

type TodoSettings* = object ## Settings for the `todo` check.
  findingMsg* =
    "TODO comment must reference an issue (e.g. TODO:1234). " &
    "An issue reference keeps follow-up work traceable."

proc runTodo*(source: string, ast: PNode, settings: TodoSettings): seq[Finding] =
  ## Check TODO markers after the first comment prefix on each source line.

  let
    marker = re2(r"(?i)^[^#]*##?[ \t]*todo(?![^\W\d])")
    valid = re2(r"(?i)^[^#]*##?[ \t]*todo[ :#][ \t]*[0-9]+(?!\w)")

  for lineNumber, line in enumerate(source.splitLines()):
    for bounds in line.findAllBounds(marker):
      if not line.contains(valid):
        result.add(
          Finding(line: lineNumber + 1, col: bounds.b - 3, msg: settings.findingMsg)
        )

let todo* = initCheck(runTodo)
  ## Validate TODO comments, requiring an issue number after the marker.

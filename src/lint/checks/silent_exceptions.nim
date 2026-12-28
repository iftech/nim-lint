# Copyright 2026 Status Research & Development GmbH
# Licensed under either of
#
#  * Apache License, version 2.0, ([LICENSE-APACHE](LICENSE-APACHE) or http://www.apache.org/licenses/LICENSE-2.0)
#  * MIT license ([LICENSE-MIT](LICENSE-MIT) or http://opensource.org/licenses/MIT)
#
# at your option. This file may not be copied, modified, or distributed except according to those terms.

## Report exceptions silenced by `discard` in `except` branches.

import compiler/ast
import ../../lint

type SilentExceptionsSettings* = object ## Settings for the `silentExceptions` check.
  findingMsg* =
    "Do not silence exceptions with `discard`. " &
    "For unexpected exceptions, raise assertively: " &
    "`except SomeError as e: raiseAssert \"Unexpected exception: \" & e.msg`. " &
    "For expected exceptions, use `expect`."

proc runSilentExceptions*(
    source: string, ast: PNode, settings: SilentExceptionsSettings
): seq[Finding] =
  ## Report direct `discard` statements in `except` branch bodies.
  var findings: seq[Finding]

  proc visit(node: PNode) =
    if node.isNil:
      return

    if node.kind == nkExceptBranch and len(node) > 0:
      let body = node[^1]
      if body.kind == nkDiscardStmt:
        findings.add(body.toFinding(settings.findingMsg))
      elif body.kind in {nkStmtList, nkStmtListExpr}:
        for statement in body:
          if statement.kind == nkDiscardStmt:
            findings.add(statement.toFinding(settings.findingMsg))

    for child in node:
      visit(child)

  visit(ast)
  findings

let silentExceptions* = initCheck(runSilentExceptions)
  ## Report exceptions silenced with `discard` in `except` branches.

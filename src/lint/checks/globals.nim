# Copyright 2026 Status Research & Development GmbH
# Licensed under either of
#
#  * Apache License, version 2.0, ([LICENSE-APACHE](LICENSE-APACHE) or http://www.apache.org/licenses/LICENSE-2.0)
#  * MIT license ([LICENSE-MIT](LICENSE-MIT) or http://opensource.org/licenses/MIT)
#
# at your option. This file may not be copied, modified, or distributed except according to those terms.

## Implementation of `globals` stock check for Lint.

import compiler/ast
import std/strutils
import ../../lint

type
  ForbiddenCategory* = enum ## Kinds of module-scope declarations a check can forbid.
    vars
    lets
    consts

  GlobalsSettings* = object ## Settings for the `globals` check.
    forbidden*: set[ForbiddenCategory] = {vars}
    findingMsg* = "`$forbiddenDeclaration` is declared at module scope. " &
      "Avoid global variables as they introduce implicit dependencies that are not " &
      "visible in function signatures, complicate testing, reduce readability, " &
      "increase code complexity, and hinder reusability by coupling functions to " &
      "external state."

func declaredName(node: PNode): string =
  ## The identifier a declaration binds, unwrapping export and pragma markers.

  case node.kind
  of nkIdent:
    node.ident.s
  of nkPragmaExpr:
    declaredName(node[0])
  of nkPostfix:
    # `name*` is an export marker: the name is the second child.
    declaredName(node[1])
  else:
    ""

func category(section: PNode): ForbiddenCategory =
  case section.kind
  of nkVarSection: ForbiddenCategory.vars
  of nkLetSection: ForbiddenCategory.lets
  else: ForbiddenCategory.consts

proc runGlobals*(source: string, ast: PNode, settings: GlobalsSettings): seq[Finding] =
  ## Run `globals` check.

  var findings: seq[Finding]

  proc report(section: PNode) =
    let category = category(section)
    if category notin settings.forbidden:
      return

    for definition in section:
      if definition.kind notin {nkIdentDefs, nkConstDef}:
        continue

      # The last two children are the type and the value, not declared names.
      for index in 0 ..< len(definition) - 2:
        let name = declaredName(definition[index])
        if len(name) > 0:
          findings.add(
            definition[index].toFinding(
              settings.findingMsg % ["forbiddenDeclaration", name]
            )
          )

  proc visit(node: PNode) =
    if node.isNil:
      return

    case node.kind
    of nkVarSection, nkLetSection, nkConstSection:
      report(node)
    of nkStmtList, nkStmtListExpr:
      for child in node:
        visit(child)
    of nkWhenStmt:
      # A `when` at module scope still declares module-scope names.
      for branch in node:
        visit(branch[^1])
    else:
      discard

  visit(ast)
  findings

let globals* = initCheck(runGlobals)
  ## Check that a file declares no module-scope variables, lets, or consts.

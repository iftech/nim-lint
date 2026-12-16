# Copyright 2026 Status Research & Development GmbH
# Licensed under either of
#
#  * Apache License, version 2.0, ([LICENSE-APACHE](LICENSE-APACHE) or http://www.apache.org/licenses/LICENSE-2.0)
#  * MIT license ([LICENSE-MIT](LICENSE-MIT) or http://opensource.org/licenses/MIT)
#
# at your option. This file may not be copied, modified, or distributed except according to those terms.

## Disallow uses of Nim's implicitly declared `result` variable.

import compiler/ast
import ../../lint

type ResultSettings* = object ## Settings for the `result` check.
  findingMsg* = "Do not use implicit `result`. Prefer an expression-based return " &
    "or an explicit `return`. See the Status Nim Style Guide: " &
    "https://status-im.github.io/nim-style-guide/language.result.html"

proc bindsResult(node: PNode): bool =
  case node.kind
  of nkIdent:
    node.ident.s == "result"
  of nkPragmaExpr, nkConstDef:
    bindsResult(node[0])
  of nkPostfix:
    bindsResult(node[1])
  of nkIdentDefs, nkVarTuple:
    for index in 0 ..< len(node) - 2:
      if bindsResult(node[index]):
        return true
    false
  of nkVarSection, nkLetSection, nkConstSection:
    for definition in node:
      if bindsResult(definition):
        return true
    false
  else:
    false

proc runResult*(
    source: string, ast: PNode, settings: ResultSettings
): seq[Finding] =
  ## Check value-returning routines independently, respecting local bindings.
  var findings: seq[Finding]
  proc visit(node: PNode, implicit: bool) =
    if node.isNil:
      return
    case node.kind
    of nkProcDef, nkFuncDef, nkMethodDef, nkConverterDef, nkLambda, nkDo,
        nkMacroDef, nkTemplateDef, nkIteratorDef:
      let params = node[paramsPos]
      var hasResult = node.kind notin {nkTemplateDef, nkIteratorDef} and
        params[0].kind != nkEmpty and
        not (params[0].kind == nkIdent and params[0].ident.s == "void")
      for index in 1 ..< len(params):
        if bindsResult(params[index]):
          hasResult = false
      visit(node[bodyPos], hasResult)
    of nkIdent:
      if implicit and node.ident.s == "result":
        findings.add(node.toFinding(settings.findingMsg))
    of nkStmtList, nkStmtListExpr, nkVarSection, nkLetSection, nkConstSection:
      var active = implicit
      for child in node:
        visit(child, active)
        if child.kind in {nkVarSection, nkLetSection, nkConstSection,
            nkIdentDefs, nkConstDef, nkVarTuple} and bindsResult(child):
          active = false
    of nkIdentDefs, nkConstDef, nkVarTuple:
      for index in len(node) - 2 ..< len(node):
        visit(node[index], implicit)
    of nkDotExpr:
      visit(node[0], implicit)
    of nkExprEqExpr, nkExprColonExpr:
      visit(node[1], implicit)
    of nkTableConstr:
      for entry in node:
        if entry.kind == nkExprColonExpr:
          visit(entry[0], implicit)
          visit(entry[1], implicit)
        else:
          visit(entry, implicit)
    of nkForStmt, nkParForStmt:
      var active = implicit
      for index in 0 ..< len(node) - 2:
        if bindsResult(node[index]):
          active = false
      visit(node[^2], implicit)
      visit(node[^1], active)
    of nkTypeSection:
      discard
    else:
      for child in node:
        visit(child, implicit)

  visit(ast, false)
  findings

let result* = initCheck(runResult)
  ## Report uses of Nim's implicitly declared `result` variable.
  ## Derived from the Status Nim Style Guide's `result` return rule:
  ## https://status-im.github.io/nim-style-guide/language.result.html

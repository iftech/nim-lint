# Copyright 2026 Status Research & Development GmbH
# Licensed under either of
#
#  * Apache License, version 2.0, ([LICENSE-APACHE](LICENSE-APACHE) or http://www.apache.org/licenses/LICENSE-2.0)
#  * MIT license ([LICENSE-MIT](LICENSE-MIT) or http://opensource.org/licenses/MIT)
#
# at your option. This file may not be copied, modified, or distributed except according to those terms.

## Parsed-AST helpers shared by Chronicles checks.

import compiler/ast

proc isLogCall*(node: PNode): bool =
  ## Recognize unqualified Chronicles-style call syntax.
  node.kind in {nkCommand, nkCall} and len(node) > 0 and node[0].kind == nkIdent and
    node[0].ident.s in ["trace", "debug", "info", "notice", "warn", "error", "fatal"]

proc messageNode*(call: PNode): PNode =
  ## Return the literal event message, or nil for a computed message.
  if len(call) > 1 and call[1].kind in {nkStrLit .. nkTripleStrLit}:
    call[1]
  else:
    nil

iterator logCalls*(ast: PNode): PNode =
  ## Walk log statements in source order without descending into their fields.
  var stack = @[ast]
  while len(stack) > 0:
    let node = stack.pop()
    if node.isNil:
      continue
    if isLogCall(node):
      yield node
    else:
      for index in countdown(node.safeLen - 1, 0):
        stack.add(node[index])

iterator logFields*(call: PNode): tuple[name: string, value: PNode, named: bool] =
  ## Yield named fields and bare selectors after the message argument.
  for index in 2 ..< len(call):
    let arg = call[index]
    case arg.kind
    of nkExprEqExpr:
      if arg[0].kind == nkIdent:
        yield (arg[0].ident.s, arg[1], true)
      elif arg[0].kind == nkAccQuoted and len(arg[0]) == 1 and arg[0][0].kind == nkIdent:
        yield (arg[0][0].ident.s, arg[1], true)
      elif arg[0].kind in {nkStrLit .. nkTripleStrLit}:
        yield (arg[0].strVal, arg[1], false)
    of nkIdent:
      yield (arg.ident.s, arg, false)
    else:
      discard

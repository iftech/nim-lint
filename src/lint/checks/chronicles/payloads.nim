# Copyright 2026 Status Research & Development GmbH
# Licensed under either of
#
#  * Apache License, version 2.0, ([LICENSE-APACHE](LICENSE-APACHE) or http://www.apache.org/licenses/LICENSE-2.0)
#  * MIT license ([LICENSE-MIT](LICENSE-MIT) or http://opensource.org/licenses/MIT)
#
# at your option. This file may not be copied, modified, or distributed except according to those terms.

## Check elevated payloads and syntactically visible bounds on payload fields.

import std/strutils
import compiler/ast
import ../../../lint
import ./private/astutils

type PayloadsSettings* = object ## Settings for `payloads`.
  levels*: seq[string] = @["warn", "error"] ## Levels that must stay payload-free.
  elevatedFields*: seq[string] = @[
    "msg", "message", "buffer", "record", "reply", "response", "rpcMsg", "data",
    "encoded", "certificate", "ticket", "key",
  ] ## Fields treated as payloads at elevated levels.
  unboundedFields*: seq[string] = @[
    "data", "buffer", "payload", "encoded", "certificate", "ticket", "signature",
    "advertisement", "msg", "message", "request", "response", "record", "addresses",
    "addrs",
  ] ## Fields requiring syntactically visible bounds at any level.
  escapes*: seq[string] = @["shortLog", "len"] ## Calls accepted as explicit bounds.
  basicTypes*: seq[string] = @[
    "bool", "int", "int8", "int16", "int32", "int64", "uint", "uint8", "uint16",
    "uint32", "uint64", "float", "float32", "float64", "char", "string", "cstring",
  ] ## Literal or conversion type names accepted without bounds.
  findingMsg*: string = "$reason" ## Message template; $reason describes the violation.

proc callsAny(node: PNode, names: seq[string]): bool =
  case node.kind
  of nkCall, nkCommand:
    if len(node) > 0 and node[0].kind == nkIdent and node[0].ident.s in names:
      return true
  of nkDotExpr:
    if len(node) == 2 and node[1].kind == nkIdent and node[1].ident.s in names:
      return true
  else:
    discard
  for child in node:
    if callsAny(child, names):
      return true

proc isBasicType(value: PNode, basicTypes: seq[string]): bool =
  let name =
    case value.kind
    of nkIntLit .. nkInt64Lit:
      "int"
    of nkUIntLit .. nkUInt64Lit:
      "uint"
    of nkFloatLit .. nkFloat128Lit:
      "float"
    of nkStrLit, nkRStrLit, nkTripleStrLit:
      "string"
    of nkCharLit:
      "char"
    of nkIdent:
      if value.ident.s in ["true", "false"]: "bool" else: ""
    of nkCall:
      if len(value) == 2 and value[0].kind == nkIdent:
        value[0].ident.s
      else:
        ""
    else:
      ""
  len(name) > 0 and name in basicTypes

proc runPayloads*(
    source: string, ast: PNode, settings: PayloadsSettings
): seq[Finding] =
  ## Check elevated logs and conventional unbounded fields without type resolution.
  for call in logCalls(ast):
    for field in logFields(call):
      if call[0].ident.s in settings.levels and field.name in settings.elevatedFields:
        result.add(
          field.value.toFinding(
            settings.findingMsg %
              ["reason", "elevated log contains payload field `$1`" % [field.name]]
          )
        )
      if field.name in settings.unboundedFields and
          not callsAny(field.value, settings.escapes) and
          not isBasicType(field.value, settings.basicTypes):
        result.add(
          field.value.toFinding(
            settings.findingMsg % [
              "reason",
              "potentially unbounded log field `$1` must use $2" %
                [field.name, settings.escapes.join(" or ")],
            ]
          )
        )

let payloads* = initCheck(runPayloads)
  ## Report elevated payloads and fields without syntactically visible bounds.

# Copyright 2026 Status Research & Development GmbH
# Licensed under either of
#
#  * Apache License, version 2.0, ([LICENSE-APACHE](LICENSE-APACHE) or http://www.apache.org/licenses/LICENSE-2.0)
#  * MIT license ([LICENSE-MIT](LICENSE-MIT) or http://opensource.org/licenses/MIT)
#
# at your option. This file may not be copied, modified, or distributed except according to those terms.

## Configure Chronicles field names and exception-text conventions.

import std/strutils
import compiler/ast
import ../../../lint
import ./private/astutils

type FieldsSettings* = object ## Settings for `fields`.
  minLength*: int = 3 ## Shortest accepted field name.
  exceptions*: seq[string] = @["id", "ip"] ## Names exempt from the minimum length.
  exceptionField*: string = "err" ## Recommended exception-text field.
  exceptionAliases*: seq[string] = @["description", "error", "message", "msg"]
    ## Fields that must not stand in for the recommended exception field.
  findingMsg*: string = "$reason" ## Message template; $reason describes the violation.

proc isExceptionText(value: PNode): bool =
  if value.kind == nkCall and len(value) > 0 and value[0].kind == nkIdent and
      value[0].ident.s == "getCurrentExceptionMsg":
    return true
  value.kind == nkDotExpr and len(value) == 2 and value[1].kind == nkIdent and
    value[1].ident.s == "msg"

proc runFields*(source: string, ast: PNode, settings: FieldsSettings): seq[Finding] =
  ## Check named and bare fields, including common exception-text aliases.
  for call in logCalls(ast):
    for field in logFields(call):
      if len(field.name) < settings.minLength and field.name notin settings.exceptions:
        let kind = if field.named: "field" else: "bare field"
        result.add(
          field.value.toFinding(
            settings.findingMsg % [
              "reason",
              "$1 '$2' is too short (needs to be at least $3 characters long)" %
                [kind, field.name, $settings.minLength],
            ]
          )
        )
      if field.name in settings.exceptionAliases and isExceptionText(field.value):
        result.add(
          field.value.toFinding(
            settings.findingMsg % [
              "reason",
              "use `$1` for exception text instead of `$2`" %
                [settings.exceptionField, field.name],
            ]
          )
        )

let fields* = initCheck(runFields)
  ## Report short field names and exception text logged under an alias.

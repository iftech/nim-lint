# Copyright 2026 Status Research & Development GmbH
# Licensed under either of
#
#  * Apache License, version 2.0, ([LICENSE-APACHE](LICENSE-APACHE) or http://www.apache.org/licenses/LICENSE-2.0)
#  * MIT license ([LICENSE-MIT](LICENSE-MIT) or http://opensource.org/licenses/MIT)
#
# at your option. This file may not be copied, modified, or distributed except according to those terms.

## Keep payload fields out of configured Chronicles log levels.

import std/strutils
import compiler/ast
import ../../../lint
import ./private/astutils

type PayloadsSettings* = object ## Settings for `payloads`.
  payloadFreeLevels*: seq[string] =
    @["warn", "error"] ## Levels that must stay payload-free.
  elevatedFields*: seq[string] ## Field names treated as payloads; empty by default.
  findingMsg*: string = "Log level `$level` must not contain payload field `$field`."
    ## Message template with $level and $field placeholders.

proc runPayloads*(
    source: string, ast: PNode, settings: PayloadsSettings
): seq[Finding] =
  ## Report configured payload fields regardless of their value's representation.
  for call in logCalls(ast):
    let level = call[0].ident.s
    if level notin settings.payloadFreeLevels:
      continue
    for field in logFields(call):
      if field.name in settings.elevatedFields:
        result.add(
          field.value.toFinding(
            settings.findingMsg % ["level", level, "field", field.name]
          )
        )

let payloads* = initCheck(runPayloads)
  ## Report payload fields at payload-free log levels.

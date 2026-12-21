import std/[assertions, os]
import lint/checks/chronicles
import ../checksupport

const source = staticRead(currentSourcePath().parentDir / "src/checks.nim")

block message_style:
  doAssert locations(findings(chronicles.messages, source)) == @[(2, 5), (3, 5)]
  doAssert findings(
    chronicles.messages,
    source,
    MessagesSettings(allowedTrailingPunctuation: {'.'}, maxSentences: 2),
  ).len == 0
  doAssert findings(chronicles.messages, "info \"\"").len == 0
  doAssert locations(
    findings(
      chronicles.messages,
      "info \"First? Second\"",
      MessagesSettings(allowedTrailingPunctuation: {'.'}),
    )
  ) == @[(1, 5)]
  doAssert locations(
    findings(
      chronicles.messages,
      "info \"First!\"",
      MessagesSettings(allowedTrailingPunctuation: {'.'}),
    )
  ) == @[(1, 5)]
  doAssert findings(
    chronicles.messages,
    "info \"First. Second\"",
    MessagesSettings(maxSentences: 2),
  ).len == 0

block field_policy:
  let defaultFields = locations(findings(chronicles.fields, source))
  doAssert defaultFields == @[(4, 35), (5, 20), (15, 16)], $defaultFields
  doAssert locations(
    findings(
      chronicles.fields,
      source,
      FieldsSettings(exceptions: @["id", "ip", "x"], exceptionAliases: @["message"]),
    )
  ) == @[(7, 47)]
  doAssert locations(
    findings(
      chronicles.fields, source, FieldsSettings(exceptionAliases: @["description"])
    )
  ) == @[(4, 35), (5, 20), (15, 16)]
  doAssert findings(
    chronicles.fields,
    source,
    FieldsSettings(exceptions: @["id", "ip", "x"], exceptionAliases: @[]),
  ).len == 0

block payload_policy:
  doAssert findings(chronicles.payloads, source).len == 0
  doAssert locations(
    findings(
      chronicles.payloads,
      source,
      PayloadsSettings(elevatedFields: @["message", "data"]),
    )
  ) == @[(7, 47), (10, 24)]
  doAssert findings(
    chronicles.payloads,
    source,
    PayloadsSettings(
      payloadFreeLevels: @["fatal"], elevatedFields: @["message", "data"]
    ),
  ).len == 0
  doAssert findings(chronicles.payloads, source, PayloadsSettings(elevatedFields: @[])).len ==
    0
  doAssert findings(
    chronicles.payloads,
    source,
    PayloadsSettings(payloadFreeLevels: @[], elevatedFields: @["message", "data"]),
  ).len == 0
  let boundedPayload = findings(
    chronicles.payloads,
    "warn \"Received\", data = packet.len",
    PayloadsSettings(elevatedFields: @["data"]),
  )
  doAssert boundedPayload.len == 1, $boundedPayload
  doAssert findings(chronicles.payloads, "warn \"Received\", ticket = value").len == 0
  let customized = findings(
    chronicles.payloads,
    "fatal \"Received\", ticket = value",
    PayloadsSettings(
      payloadFreeLevels: @["fatal"],
      elevatedFields: @["ticket"],
      findingMsg: "$level/$field ($$)",
    ),
  )
  doAssert customized.len == 1
  doAssert customized[0].msg == "fatal/ticket ($)"

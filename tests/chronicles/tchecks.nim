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
  doAssert locations(findings(chronicles.messages, "info \"\"")) == @[(1, 5)]
  doAssert findings(chronicles.messages, "info \"\"", MessagesSettings(minSentences: 0)).len ==
    0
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
    MessagesSettings(minSentences: 2, maxSentences: 2),
  ).len == 0
  doAssert locations(
    findings(chronicles.messages, "info \"First\"", MessagesSettings(minSentences: 2))
  ) == @[(1, 5)]

block field_policy:
  doAssert locations(findings(chronicles.fields, source)) ==
    @[(5, 20), (7, 47), (15, 16)]
  doAssert locations(
    findings(chronicles.fields, source, FieldsSettings(exceptions: @["id", "ip", "x"]))
  ) == @[(7, 47)]
  doAssert locations(
    findings(
      chronicles.fields, source, FieldsSettings(exceptionAliases: @["description"])
    )
  ) == @[(5, 20), (15, 16)]
  doAssert findings(
    chronicles.fields,
    source,
    FieldsSettings(exceptions: @["id", "ip", "x"], exceptionAliases: @[]),
  ).len == 0

block payload_policy:
  doAssert locations(findings(chronicles.payloads, source)) ==
    @[(7, 47), (7, 47), (10, 24), (10, 24), (11, 25), (14, 24)]
  doAssert locations(
    findings(chronicles.payloads, source, PayloadsSettings(levels: @["fatal"]))
  ) == @[(7, 47), (10, 24), (11, 25), (14, 24)]
  doAssert locations(
    findings(chronicles.payloads, source, PayloadsSettings(unboundedFields: @[]))
  ) == @[(7, 47), (10, 24)]
  doAssert findings(
    chronicles.payloads,
    source,
    PayloadsSettings(elevatedFields: @[], unboundedFields: @[]),
  ).len == 0

import std/[assertions, os, sequtils]
import lint/checks/result
import checksupport

const source = staticRead(currentSourcePath().parentDir / "src/resultusage.nim")
let found = findings(result.result, source)

block explicit_result_is_not_reported:
  doAssert found.allIt(it.line > 3)

block implicit_result_is_reported_in_each_routine:
  doAssert found.mapIt(it.line) == @[5, 6, 7, 8, 9]

block custom_message:
  let custom = findings(result.result, source, ResultSettings(findingMsg: "Avoid result"))
  doAssert custom[0].msg == "Avoid result"

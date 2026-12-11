import std/assertions
import lint/checks/header
import checksupport

block prefix_and_newlines:
  let settings = HeaderSettings(header: "# license\n")
  for source in ["# license\nvar x = 1", "# license\r\nvar x = 1"]:
    doAssert findings(header.header, source, settings).len == 0
  doAssert locations(findings(header.header, "var x = 1", settings)) == @[(1, 0)]

block custom_message:
  let settings = HeaderSettings(header: "# required", findingMsg: "missing header")
  doAssert findings(header.header, "", settings)[0].msg == settings.findingMsg

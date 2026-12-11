import std/assertions
import lint/checks/patterns
import checksupport

block matches_and_exceptions:
  let settings = PatternsSettings(forbidden: @[r"bad\d*"], allowed: @["bad1"])
  doAssert locations(findings(patterns.patterns, "# bad1 bad12 bad\n# bad2", settings)) ==
    @[(1, 7), (1, 13), (2, 2)]
  doAssert findings(patterns.patterns, "# bad").len == 0

block raw_source_and_message_substitution:
  let settings = PatternsSettings(
    forbidden: @["bad"], findingMsg: "$forbiddenMatch/$forbiddenPattern/$$"
  )
  let found = findings(patterns.patterns, "let s = \"bad\" # bad", settings)
  doAssert locations(found) == @[(1, 9), (1, 16)]
  doAssert found[0].msg == "bad/bad/$"

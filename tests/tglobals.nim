import std/assertions
import lint/checks/globals
import checksupport

block categories:
  const source = "var a = 1\nlet b = 2\nconst c = 3"
  doAssert locations(findings(globals.globals, source)) == @[(1, 4)]
  for (categories, expected) in [
    ({vars, lets}, @[(1, 4), (2, 4)]),
    ({lets}, @[(2, 4)]),
    ({consts}, @[(3, 6)]),
    ({vars, lets, consts}, @[(1, 4), (2, 4), (3, 6)]),
    ({}, @[]),
  ]:
    doAssert locations(findings(globals.globals, source,
      GlobalsSettings(forbidden: categories))) == expected

block names_and_conditional_declarations:
  doAssert locations(findings(globals.globals,
    "var a, b: int\nvar public* = 1\nvar local {.threadvar.}: int\n" &
    "when true:\n  var x = 1\nelse:\n  var y = 2")) ==
    @[(1, 4), (1, 7), (2, 10), (3, 10), (5, 6), (7, 6)]

block local_scopes:
  for routine in ["proc", "func", "template", "macro", "iterator", "converter", "method"]:
    doAssert findings(globals.globals,
      routine & " example() =\n  var x = 1\n  let y = 2\n  const z = 3",
      GlobalsSettings(forbidden: {vars, lets, consts})).len == 0

block default_message:
  let found = findings(globals.globals, "var counter = 0")
  doAssert found.len == 1
  doAssert found[0].msg ==
    "`counter` is declared at module scope. " &
    "Avoid global variables as they introduce implicit dependencies that are not " &
    "visible in function signatures, complicate testing, reduce readability, " &
    "increase code complexity, and hinder reusability by coupling functions to " &
    "external state."

block custom_message:
  let found = findings(globals.globals, "var x = 1",
    GlobalsSettings(findingMsg: "forbidden: $forbiddenDeclaration"))
  doAssert found[0].msg == "forbidden: x"

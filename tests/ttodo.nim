import std/assertions
import lint/checks/todo
import checksupport

block valid_references:
  doAssert findings(todo.todo,
    "# TODO:1234\n# todo 1234\n# Todo#1234\n## toDO: 1234 explanation").len == 0

block missing_references:
  doAssert locations(findings(todo.todo,
    "# TODO\n# TODO later\n# TODO1234\n# TODO:abc\n# TODO:123abc")) ==
    @[(1, 2), (2, 2), (3, 2), (4, 2), (5, 2)]

block marker_position:
  doAssert locations(findings(todo.todo,
    "  #\ttoDO later\nlet x = 1 # TODO\n## TODO\n" &
    "# explain TODO\n# todolist\n#[ TODO ]#\n##[ TODO ]##")) ==
    @[(1, 4), (2, 12), (3, 3)]

block raw_source_and_custom_message:
  let found = findings(todo.todo, "let s = \"# TODO\"",
    TodoSettings(findingMsg: "Link an issue"))
  doAssert locations(found) == @[(1, 11)]
  doAssert found[0].msg == "Link an issue"

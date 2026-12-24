import std/assertions
import compiler/ast
import lint
import lint/evaluation
import lint/checks as stock
import lint/checks/header

block imports_and_settings:
  let config = lintConfig:
    sources = ["src"]
    step "Policy":
      check header:
        settings:
          header = "# required"
      check stock.patterns:
        severity = error
        settings:
          forbidden = ["bad"]
          includeComments = true
  doAssert config.sources == @["src"]
  let checks = config.steps[0].checks
  doAssert checks.len == 2 and checks[0].name == "header"
  doAssert checks[0].run("# required", nil).len == 0
  doAssert checks[1].severity == Severity.error
  doAssert checks[1].run("# bad", nil).len == 1

block legacy_and_semantic_constructors:
  type Settings = object
    value: int = 2
  proc ordinary(source: string, ast: PNode, s: Settings): seq[Finding] =
    @[Finding(line: s.value)]
  proc typed(source: string, ast, tree: PNode, s: Settings): seq[Finding] =
    ordinary(source, ast, s)
  proc legacy(ast: PNode, s: Settings): seq[Finding] = ordinary("", ast, s)
  {.push warning[Deprecated]: off.}
  let old = Linter().addCheck(legacy, Settings(value: 3))
  {.pop.}
  let modern = initCheck(ordinary, old.defaults)
  doAssert old.run("", nil, old.defaults) == modern.run("", nil, modern.defaults)
  let semantic = initCheck(typed, Settings(value: 4))
  doAssert semantic.run("", nil, nil, semantic.defaults)[0].line == 4

static:
  doAssert not compiles(block:
    discard lintConfig:
      step "Invalid":
        check header:
          settings:
            misspelled = true
  )
  doAssert not compiles(block:
    discard lintConfig:
      step "Invalid":
        semCheck header:
          severity = hint
  )

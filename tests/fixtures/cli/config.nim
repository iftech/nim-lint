import lint
import lint/checks/header
import lint/checks/patterns
import lint/checks/globals
import compiler/ast
type Settings = object
proc semantic(source: string, ast, typed: PNode, settings: Settings): seq[Finding] = @[]
let typed = initCheck(semantic)
runLint:
  sources = ["input.nim"]
  step "Stock":
    check header:
      severity = hint
    check patterns:
      severity = hint
    check globals:
      severity = error
  step "Semantic":
    semCheck typed:
      severity = hint

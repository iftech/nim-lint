import std/sequtils
import compiler/[parser, idents, options]
import lint

proc findings*[S](check: Check[S], source: string, settings: S): seq[Finding] =
  let ast = parseString(source, newIdentCache(), newPartialConfigRef(), "input.nim")
  check.run(source, ast, settings)

proc findings*[S](check: Check[S], source: string): seq[Finding] =
  findings(check, source, check.defaults)

proc locations*(findings: seq[Finding]): seq[tuple[line, col: int]] =
  findings.mapIt((it.line, it.col))

# Package

version = "1.3.6"
author = "Constantine Molchanov"
description = "Linting toolkit for Nim projects."
license = "MIT or Apache License 2.0"
srcDir = "src"

# Dependencies

requires "nim >= 2.2.0"
requires "glob >= 0.11.3"
requires "regex >= 0.21.0"

taskRequires "test", "chronicles >= 0.12.4"

task apidocs, "Generate the API docs":
  exec "nim doc --outdir:htmldocs/api --project src/lint.nim"
  exec "nim doc --outdir:htmldocs/api/lint --project src/lint/checks.nim"

task bookIndex, "Generate the book index":
  exec "nim book --index:only docs"

task book, "Generate the book":
  exec "nim book docs"
  cpFile("htmldocs/intro.html", "htmldocs/index.html")
  cpFile("LICENSE-APACHEv2", "htmldocs/LICENSE-APACHEv2")
  cpFile("LICENSE-MIT", "htmldocs/LICENSE-MIT")

task docs, "Generate the documentation":
  rmDir "htmldocs"
  exec "nimble apidocs"
  exec "nimble bookIndex"
  exec "nimble book"

task lint, "Run the code checks":
  exec "nim r -d:release linter.nim"

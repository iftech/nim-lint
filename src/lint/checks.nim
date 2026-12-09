# Copyright 2026 Status Research & Development GmbH
# Licensed under either of
#
#  * Apache License, version 2.0, ([LICENSE-APACHE](LICENSE-APACHE) or http://www.apache.org/licenses/LICENSE-2.0)
#  * MIT license ([LICENSE-MIT](LICENSE-MIT) or http://opensource.org/licenses/MIT)
#
# at your option. This file may not be copied, modified, or distributed except according to those terms.

## Stock checks shipped with Lint.

import compiler/ast
import std/[strutils, enumerate, sequtils]
import regex
import ../lint

type
  HeaderSettings* = object ## Settings for the `header`_ check.
    header*: string
    findingMsg* = "Missing or incorrect header."

  PatternsSettings* = object ## Settings for the `patterns`_ check.
    forbidden*: seq[string]
    allowed*: seq[string]
    findingMsg* = "`$forbiddenMatch` matches `$forbiddenPattern`."

func runHeader(source: string, ast: PNode, settings: HeaderSettings): seq[Finding] =
  if not source.replace("\r\n", "\n").startsWith(settings.header.replace("\r\n", "\n")):
    return @[Finding(line: 1, col: 0, msg: settings.findingMsg)]

func runPatterns(source: string, ast: PNode, settings: PatternsSettings): seq[Finding] =
  let
    forbiddenRegexes = settings.forbidden.mapIt(re2(it))
    allowedRegexes = settings.allowed.mapIt(re2(it))

  for linenum, line in enumerate(splitLines(source)):
    for i, forbiddenRegex in forbiddenRegexes:
      let forbiddenPattern = settings.forbidden[i]

      for bounds in line.findAllBounds(forbiddenRegex):
        block validateMatch:
          let forbiddenMatch = line[bounds]

          for allowedRegex in allowedRegexes:
            if forbiddenMatch.match(allowedRegex):
              break validateMatch

          result.add(
            Finding(
              line: linenum + 1,
              col: bounds.a,
              msg:
                settings.findingMsg %
                ["forbiddenMatch", forbiddenMatch, "forbiddenPattern", forbiddenPattern],
            )
          )
let
  linter = Linter()
  header* = linter.addCheck(runHeader) ## Check that a file starts with the given header.
  patterns* = linter.addCheck(runPatterns)
    ## Check that a file doesn't contain forbidden regex patterns.

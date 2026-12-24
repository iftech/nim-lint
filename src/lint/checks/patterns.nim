# Copyright 2026 Status Research & Development GmbH
# Licensed under either of
#
#  * Apache License, version 2.0, ([LICENSE-APACHE](LICENSE-APACHE) or http://www.apache.org/licenses/LICENSE-2.0)
#  * MIT license ([LICENSE-MIT](LICENSE-MIT) or http://opensource.org/licenses/MIT)
#
# at your option. This file may not be copied, modified, or distributed except according to those terms.

## Implementation of `patterns` stock check for Lint.

import compiler/ast
import std/[strutils, enumerate, sequtils, parseutils]
import regex
import ../../lint

type PatternsSettings* = object ## Settings for the `patterns` check.
  forbidden*: seq[string]
  allowed*: seq[string]
  includeComments* = false ## Search lines starting with `#`, including doc comments.
  findingMsg* = "`$forbiddenMatch` matches `$forbiddenPattern`."

func runPatterns*(
    source: string, ast: PNode, settings: PatternsSettings
): seq[Finding] =
  ## Run `patterns` check.

  let
    forbiddenRegexes = settings.forbidden.mapIt(re2(it))
    allowedRegexes = settings.allowed.mapIt(re2(it))

  for linenum, line in enumerate(splitLines(source)):
    if not settings.includeComments:
      let headingSpacesCount = line.skipWhitespace()
      if headingSpacesCount < len(line) and line[headingSpacesCount] == '#':
        continue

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

let patterns* = initCheck(runPatterns)
  ## Check that a file doesn't contain forbidden regex patterns.

# Copyright 2026 Status Research & Development GmbH
# Licensed under either of
#
#  * Apache License, version 2.0, ([LICENSE-APACHE](LICENSE-APACHE) or http://www.apache.org/licenses/LICENSE-2.0)
#  * MIT license ([LICENSE-MIT](LICENSE-MIT) or http://opensource.org/licenses/MIT)
#
# at your option. This file may not be copied, modified, or distributed except according to those terms.

## Configure Chronicles event-message punctuation and sentence counts.

import std/strutils
import compiler/ast
import ../../../lint
import ./private/astutils

type MessagesSettings* = object ## Settings for `messages`.
  allowedTrailingPunctuation*: set[char] = {}
    ## Allowed sentence-ending punctuation at the end of a message.
  sentencePunctuation*: set[char] = {'.', '!', '?'}
    ## Punctuation followed by whitespace separates sentences.
  minSentences*: Natural = 1
  maxSentences*: Positive = 1
  findingMsg*: string = "$reason" ## Message template; $reason describes the violation.

proc runMessages*(
    source: string, ast: PNode, settings: MessagesSettings
): seq[Finding] =
  ## Check literal messages; sentence counting is independent of trailing policy.
  for call in logCalls(ast):
    let node = messageNode(call)
    if node.isNil:
      continue
    let message = node.strVal.strip()
    if len(message) > 0 and message[^1] in settings.sentencePunctuation and
        message[^1] notin settings.allowedTrailingPunctuation:
      result.add(
        node.toFinding(
          settings.findingMsg %
            ["reason", "log message must not end with this punctuation"]
        )
      )
    var sentenceCount = if len(message) == 0: 0 else: 1
    for index in 0 ..< len(message) - 1:
      if message[index] in settings.sentencePunctuation and
          message[index + 1] in Whitespace:
        inc sentenceCount
    if sentenceCount < settings.minSentences:
      result.add(
        node.toFinding(
          settings.findingMsg % [
            "reason",
            "log message must contain at least $1 sentences" % [$settings.minSentences],
          ]
        )
      )
    if sentenceCount > settings.maxSentences:
      result.add(
        node.toFinding(
          settings.findingMsg % [
            "reason",
            "log message must contain no more than $1 sentences" %
              [$settings.maxSentences],
          ]
        )
      )

let messages* = initCheck(runMessages)
  ## Report Chronicles message punctuation and sentence-count violations.

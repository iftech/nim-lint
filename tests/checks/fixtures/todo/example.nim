# No finding: accepted forms with a separator, optional spaces, and decimal issue number.
# TODO:1234
# TODO 1234
# todo#1234
## toDO: 1234 explanation

# Finding: the marker has no issue number.
# TODO

# Finding: the token after the marker is not a separator followed by digits.
# TODO later

# Finding: digits must not be followed by an identifier suffix.
# TODO:1234abc

# Finding: digits immediately after the marker lack a separator.
# TODO1234

# Finding: mentioning an issue later in the description does not satisfy the rule.
# TODO discuss this in #1234

# No finding: comments that mention TODO later, or words that only start with it,
# are ignored.
# explain TODO
# todolist

# Finding: trailing comments are checked, and the marker needs an issue number.
discard 1 # TODO

# No finding: block-comment syntax is not recognized as a TODO marker here.
#[ TODO ]#

# Finding: matching is raw text, not syntax-aware, so a string containing
# a TODO comment can be reported.
discard "# TODO"

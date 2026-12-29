# No finding: this comment line is skipped because includeComments is false,
# even though it contains the forbidden pattern "regex fixture".
# regex fixture

# No finding: the allowed expression accepts the empty and literal integer arguments.
PeerId.random()
PeerId.random(42); PeerId.random(-7)

# Finding: the allowed expression does not accept a variable or an expression
# that is not a literal integer.
PeerId.random(seed); PeerId.random(42 + 1)

# Finding: the second forbidden pattern matches both calls on this line.
future.withTimeout(1.sec); future.withTimeout(25.milliseconds)

# No finding for patterns: this comment line is skipped.
# The TODO check reports it separately because it has no issue number.
# TODO PeerId.random(comment)

# Finding: patterns search raw source, so the call inside the string literal is reported.
let text = "PeerId.random(string)"

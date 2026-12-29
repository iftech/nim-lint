import chronicles

type
  Raw = object
    bytes: seq[byte]
  Formatted = object
    bytes: seq[byte]

# No finding: this formatter makes `Formatted` a known bounded representation.
chronicles.formatIt(Formatted):
  it.bytes.len

# Finding: `Raw` has no formatter, outer bounding call, or trusted type.
debug "Raw", payload = Raw(bytes: @[1.byte])

# No finding: `Formatted` has a `formatIt` implementation above.
debug "Formatted", payload = Formatted(bytes: @[1.byte])

# No finding: the outer `len` call is in the default `boundingCalls`.
debug "Bounded", payload = @[1.byte].len

# No finding: basic scalar values are bounded.
debug "Basic", count = 42

type RawList = seq[Raw]

# Finding: a sequence whose element type is unbounded.
debug "Sequence", items = @[Raw(bytes: @[1.byte])]

# Finding: an array whose element type is unbounded.
debug "Array", items = [Raw(bytes: @[1.byte])]

# Finding: a type alias for an unbounded sequence is reported as a collection.
debug "Alias", items = RawList(@[Raw(bytes: @[1.byte])])

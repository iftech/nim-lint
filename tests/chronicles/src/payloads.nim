import chronicles

type
  Raw = object
    bytes: seq[byte]
  Formatted = object
    bytes: seq[byte]

chronicles.formatIt(Formatted):
  it.bytes.len

debug "Raw", payload = Raw(bytes: @[1.byte])
debug "Formatted", payload = Formatted(bytes: @[1.byte])
debug "Bounded", payload = @[1.byte].len
debug "Basic", count = 42

type RawList = seq[Raw]

debug "Sequence", items = @[Raw(bytes: @[1.byte])]
debug "Array", items = [Raw(bytes: @[1.byte])]
debug "Alias", items = RawList(@[Raw(bytes: @[1.byte])])

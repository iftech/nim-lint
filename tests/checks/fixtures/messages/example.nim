# No finding: one sentence without trailing punctuation.
info "Started"

# Finding (default settings): trailing punctuation is disallowed by default.
# The example config allows `.` as trailing punctuation.
info("Started.")

# Finding (default settings): two sentences exceed the default limit of one.
# The example config raises the limit to five sentences.
info "Started. Listening"

# Finding (example config): `?` is not in allowedTrailingPunctuation.
info "Is this ready?"

# Finding (example config): six sentences exceed maxSentences = 5.
info "One. Two. Three. Four. Five. Six"

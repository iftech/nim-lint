# Finding (default settings): `id` is shorter than the default minimum
# of 3 characters. The example config lists `id` in `exceptions`.
info "Started", peer = value, id = value

# Finding: `x` is too short unless configured as an exception.
info "Started", x = value

# No finding: `err` is the recommended exception-text field.
warn "Failed", err = exc.msg

# Finding: `message` is an exception-text alias in the example config.
warn "Failed", message = getCurrentExceptionMsg()

# Finding: bare field names follow the same length rule.
info "Started", x

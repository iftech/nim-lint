# No finding: debug is not a payload-free level.
debug "Received", data = packet.len

# No finding: `count` is not an elevated field.
warn "Received", count = packet.len

# Finding: `data` is an elevated field at the payload-free warn level,
# regardless of the field value's type or representation.
warn "Received", data = packet

# No finding: debug is not a payload-free level.
debug "Received", data = packet

# No finding: info is not a payload-free level.
info "Count", payload = int(value)

# No finding: info is not a payload-free level.
info "Count", data = 42

# No finding: info is not a payload-free level.
info "Count", payload = value

# No finding: unqualified calls to unrelated procs are not treated as Chronicles logs.
unrelated "Ignore.", x = value

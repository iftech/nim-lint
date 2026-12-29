# Finding: direct `discard` in an except branch with a specific exception type.
try:
  something()
except SomeError:
  discard

# Finding: bare except handler with `discard`.
try:
  something()
except:
  discard

# Finding: `discard value` in an except branch with an `as` binding.
try:
  something()
except SomeError as e:
  discard e

# No finding: unexpected exceptions are raised assertively.
try:
  something()
except SomeError as e:
  raiseAssert "Unexpected exception: " & e.msg

# No finding: re-raising is not silenced.
try:
  something()
except SomeError:
  raise

# No finding: the handler does real work instead of discarding.
try:
  something()
except SomeError:
  echo "handled"

# No finding: discard in a finally block is not an except branch.
try:
  something()
finally:
  discard

# No finding: discard nested inside another statement in the handler is not reported.
try:
  something()
except SomeError:
  if condition:
    discard

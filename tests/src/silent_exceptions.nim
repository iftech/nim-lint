try:
  something()
except SomeError:
  discard
except:
  discard
except SomeError as e:
  discard e
try:
  something()
except SomeError as e:
  raiseAssert "Unexpected exception: " & e.msg
try:
  something()
except SomeError:
  raise
try:
  something()
except SomeError:
  echo "handled"
try:
  something()
finally:
  discard
try:
  something()
except SomeError:
  if condition:
    discard

proc explicitResult(): int =
  # No finding: declaring a variable named `result` binds the name explicitly.
  var result: int
  # No finding: this use refers to the explicitly declared variable.
  result = 1

# Finding: assigns to the implicit `result` variable of a proc.
proc example(): int = result = 1

# Finding: uses the implicit `result` variable of a func.
func function(): int = result = 1

# Finding: uses the implicit `result` variable of a method.
method example(): int = result = 1

# Finding: uses the implicit `result` variable of a macro.
macro expand(): int = result = 1

# Finding: uses the implicit `result` variable of a converter.
converter convert(): int = result = 1

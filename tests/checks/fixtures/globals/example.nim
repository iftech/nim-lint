# Finding: a mutable module-scope declaration (`vars`).
var counter = 0

# Finding: each declared name is reported separately (`first` and `second`).
var
  first, second: int

# Finding: exported module-scope variables are reported too.
var exported* = 1

# Finding: `threadvar` declarations are module-scope variables.
var threaded {.threadvar.}: int

# Finding: `let` is reported when `lets` is in `forbidden`.
let limit = 10

# Finding: `const` is reported when `consts` is in `forbidden`.
const name = "globals"

# Finding: declarations in both module-scope `when` branches are reported,
# even though only one branch is active at compile time.
when defined(linux):
  var conditional = 1
else:
  var conditional = 2

# No finding: declarations inside routines are local.
proc locals() =
  var localVar = 1
  let localLet = 2
  const localConst = 3
  echo localVar, localLet, localConst

# No finding: declarations inside a template body are not module-scope declarations.
template body() =
  var templateVar = 1
  echo templateVar

locals()
body()

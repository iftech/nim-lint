var counter = 0
var
  first, second: int
var exported* = 1
var threaded {.threadvar.}: int
let limit = 10
const name = "globals"

when defined(linux):
  var conditional = 1
else:
  var conditional = 2

proc locals() =
  var localVar = 1
  let localLet = 2
  const localConst = 3
  echo localVar, localLet, localConst

template body() =
  var templateVar = 1
  echo templateVar

locals()
body()

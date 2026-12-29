# No finding: declarations inside routines are local, regardless of the routine kind.
proc exampleProc() =
  var x = 1
  let y = 2
  const z = 3

func exampleFunc() =
  var x = 1
  let y = 2
  const z = 3

template exampleTemplate() =
  var x = 1
  let y = 2
  const z = 3

macro exampleMacro() =
  var x = 1
  let y = 2
  const z = 3

iterator exampleIterator(): int =
  var x = 1
  let y = 2
  const z = 3
  yield x

converter exampleConverter(x: int): string =
  var local = 1
  let y = 2
  const z = 3
  $local

method exampleMethod() =
  var x = 1
  let y = 2
  const z = 3

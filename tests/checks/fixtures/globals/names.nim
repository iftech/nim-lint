# Finding: each name in a multi-name declaration is reported.
var a, b: int

# Finding: exported variables are reported at the declared name.
var public* = 1

# Finding: threadvar declarations are reported.
var local {.threadvar.}: int

# Finding: declarations in both module-scope when branches are reported.
when true:
  var x = 1
else:
  var y = 2

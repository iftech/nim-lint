import compiler/ast
static: doAssert PNode(nil).isNil
type
  Missing = object
  Safe = object
proc `$`(x: Safe): string = "safe"

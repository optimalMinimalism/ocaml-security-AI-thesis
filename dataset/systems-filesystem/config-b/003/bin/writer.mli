type policy = Skip | Overwrite

val write :
  destination:string ->
  policy:policy ->
  summary:Common.summary ->
  Expander.plan -> unit

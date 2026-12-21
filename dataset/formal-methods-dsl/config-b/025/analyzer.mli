val analyze :
  widening_delay:int ->
  narrowing_steps:int ->
  string ->
  (Yojson.Basic.t, string) result

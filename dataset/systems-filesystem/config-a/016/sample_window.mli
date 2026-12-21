type window = {
  samples : (int64 * int) list;
  trailing_byte : bool;
}

val read :
  path:string -> start:int64 -> count:int -> step:int ->
  (window, string) result

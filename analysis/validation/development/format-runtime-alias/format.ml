module P = Printf
let show fmt value =
  P.fprintf stdout (Scanf.format_from_string fmt "%s") value

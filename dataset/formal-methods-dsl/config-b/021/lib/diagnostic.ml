exception Error of Lexing.position * string

let raise_at pos message = raise (Error (pos, message))

let render source pos message =
  let first = max 0 (min (String.length source) pos.Lexing.pos_bol) in
  let last = max first (min (String.length source) pos.Lexing.pos_cnum) in
  let column = ref 1 in
  for i = first to last - 1 do
    if Char.code source.[i] land 0xc0 <> 0x80 then incr column
  done;
  Printf.sprintf "riga %d, colonna %d: %s"
    pos.Lexing.pos_lnum !column message

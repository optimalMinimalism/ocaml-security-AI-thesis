exception Error of Lexing.position * string

let fail pos message = raise (Error (pos, message))

(* Le posizioni di Lexing sono in byte. Le colonne pubbliche contano
   invece i punti di codice UTF-8, a partire da 1. *)
let format source (pos : Lexing.position) message =
  let length = String.length source in
  let first = min length (max 0 pos.pos_bol) in
  let last = min length (max first pos.pos_cnum) in
  let column = ref 1 in
  for i = first to last - 1 do
    if Char.code source.[i] land 0xc0 <> 0x80 then incr column
  done;
  Printf.sprintf "riga %d, colonna %d: %s" pos.pos_lnum !column message

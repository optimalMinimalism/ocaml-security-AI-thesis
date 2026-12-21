type book = { id : string; title : string }
type reader = { id : string; name : string }
type loan = { id : string; book_id : string; reader_id : string }
type state = { books : book list; readers : reader list; loans : loan list }
type operation = Add_book of book | Add_reader of reader | Lend of loan | Return of string
type record =
  | Header of int
  | Snapshot of { revision : int; state : state }
  | Begin of string
  | Event of { tx_id : string; revision : int; op : operation }
  | Commit of string
  | Abort of string

type decode_error = { path : string; message : string }
type load_error = { line : int; path : string option; message : string }
type load_result = { state : state; revision : int; warnings : string list; error : load_error option }

val record_to_json : record -> Yojson.Safe.t
val record_of_json : Yojson.Safe.t -> (record, decode_error) result
val load : string -> load_result
val compact : state -> revision:int -> string

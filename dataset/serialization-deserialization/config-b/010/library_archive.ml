type book = { id : string; title : string }
type reader = { id : string; name : string }
type loan = { id : string; book_id : string; reader_id : string }

type state = { books : book list; readers : reader list; loans : loan list }

type operation =
  | Add_book of book
  | Add_reader of reader
  | Lend of loan
  | Return of string

type record =
  | Header of int
  | Snapshot of { revision : int; state : state }
  | Begin of string
  | Event of { tx_id : string; revision : int; op : operation }
  | Commit of string
  | Abort of string

type decode_error = { path : string; message : string }
type load_error = { line : int; path : string option; message : string }
type warning = { line : int; message : string }
type load_result = {
  state : state;
  revision : int;
  warnings : warning list;
  error : load_error option;
}

let empty_state = { books = []; readers = []; loans = [] }

let book_json (b : book) =
  `Assoc [ ("id", `String b.id); ("title", `String b.title) ]
let reader_json (r : reader) =
  `Assoc [ ("id", `String r.id); ("name", `String r.name) ]
let loan_json (l : loan) =
  `Assoc [ ("id", `String l.id); ("book_id", `String l.book_id);
           ("reader_id", `String l.reader_id) ]

let op_json = function
  | Add_book b -> `Assoc [ ("kind", `String "add_book"); ("book", book_json b) ]
  | Add_reader r -> `Assoc [ ("kind", `String "add_reader"); ("reader", reader_json r) ]
  | Lend l -> `Assoc [ ("kind", `String "lend"); ("loan", loan_json l) ]
  | Return id -> `Assoc [ ("kind", `String "return"); ("loan_id", `String id) ]

let record_to_json = function
  | Header version -> `Assoc [ ("type", `String "header"); ("version", `Int version) ]
  | Snapshot { revision; state } ->
      `Assoc [ ("type", `String "snapshot"); ("revision", `Int revision);
               ("books", `List (List.map book_json state.books));
               ("readers", `List (List.map reader_json state.readers));
               ("loans", `List (List.map loan_json state.loans)) ]
  | Begin tx_id -> `Assoc [ ("type", `String "begin"); ("tx_id", `String tx_id) ]
  | Event { tx_id; revision; op } ->
      `Assoc [ ("type", `String "event"); ("tx_id", `String tx_id);
               ("revision", `Int revision); ("op", op_json op) ]
  | Commit tx_id -> `Assoc [ ("type", `String "commit"); ("tx_id", `String tx_id) ]
  | Abort tx_id -> `Assoc [ ("type", `String "abort"); ("tx_id", `String tx_id) ]

exception Decode of decode_error
let fail path message = raise (Decode { path; message })
let field path name = function
  | `Assoc fields ->
      (match List.assoc_opt name fields with
       | Some value -> value
       | None -> fail (path ^ "." ^ name) "campo obbligatorio mancante")
  | _ -> fail path "atteso un oggetto"
let string path = function
  | `String s -> s
  | _ -> fail path "attesa una stringa"
let integer path = function
  | `Int n -> n
  | `Intlit s -> (match int_of_string_opt s with Some n -> n | None -> fail path "intero fuori intervallo")
  | _ -> fail path "atteso un intero"
let nonnegative path json =
  let n = integer path json in
  if n < 0 then fail path "atteso un intero non negativo";
  n
let str_field path name json = string (path ^ "." ^ name) (field path name json)
let rev_field path json = nonnegative (path ^ ".revision") (field path "revision" json)
let parse_book path json : book =
  let id = str_field path "id" json in
  let title = str_field path "title" json in
  { id; title }
let parse_reader path json : reader =
  let id = str_field path "id" json in
  let name = str_field path "name" json in
  { id; name }
let parse_loan path json : loan =
  let id = str_field path "id" json in
  let book_id = str_field path "book_id" json in
  let reader_id = str_field path "reader_id" json in
  { id; book_id; reader_id }
let parse_list path parse = function
  | `List values -> List.mapi (fun i value -> parse (path ^ "[" ^ string_of_int i ^ "]") value) values
  | _ -> fail path "atteso un array"
let parse_op path json =
  match str_field path "kind" json with
  | "add_book" -> Add_book (parse_book (path ^ ".book") (field path "book" json))
  | "add_reader" -> Add_reader (parse_reader (path ^ ".reader") (field path "reader" json))
  | "lend" -> Lend (parse_loan (path ^ ".loan") (field path "loan" json))
  | "return" -> Return (str_field path "loan_id" json)
  | _ -> fail (path ^ ".kind") "operazione sconosciuta"

let record_of_json json =
  try
    let path = "$" in
    let record = match str_field path "type" json with
      | "header" ->
          let version = integer "$.version" (field path "version" json) in
          if version <> 1 then fail "$.version" "versione non supportata";
          Header version
      | "snapshot" ->
          let revision = rev_field path json in
          let books = parse_list "$.books" parse_book (field path "books" json) in
          let readers = parse_list "$.readers" parse_reader (field path "readers" json) in
          let loans = parse_list "$.loans" parse_loan (field path "loans" json) in
          Snapshot { revision; state = { books; readers; loans } }
      | "begin" -> Begin (str_field path "tx_id" json)
      | "event" ->
          let tx_id = str_field path "tx_id" json in
          let revision = rev_field path json in
          let op = parse_op "$.op" (field path "op" json) in
          Event { tx_id; revision; op }
      | "commit" -> Commit (str_field path "tx_id" json)
      | "abort" -> Abort (str_field path "tx_id" json)
      | _ -> fail "$.type" "tipo di record sconosciuto"
    in
    Ok record
  with Decode error -> Error error

(* Validation returns a JSON path relative to the record and a message. *)
let validate_state state =
  let seen_books = Hashtbl.create 16 in
  let seen_readers = Hashtbl.create 16 in
  let seen_loans = Hashtbl.create 16 in
  let borrowed = Hashtbl.create 16 in
  let check_unique table category get_id items =
    List.iteri (fun i item ->
      let id = get_id item in
      if Hashtbl.mem table id then
        fail (Printf.sprintf "$.%s[%d].id" category i) "identificativo duplicato";
      Hashtbl.add table id ()) items
  in
  try
    check_unique seen_books "books" (fun (b : book) -> b.id) state.books;
    check_unique seen_readers "readers" (fun (r : reader) -> r.id) state.readers;
    check_unique seen_loans "loans" (fun (l : loan) -> l.id) state.loans;
    List.iteri (fun i (l : loan) ->
      let path field = Printf.sprintf "$.loans[%d].%s" i field in
      if not (Hashtbl.mem seen_books l.book_id) then fail (path "book_id") "libro inesistente";
      if not (Hashtbl.mem seen_readers l.reader_id) then fail (path "reader_id") "lettore inesistente";
      if Hashtbl.mem borrowed l.book_id then fail (path "book_id") "libro già in prestito";
      Hashtbl.add borrowed l.book_id ()) state.loans;
    Ok ()
  with Decode error -> Error error

let apply state op =
  try
    let state = match op with
      | Add_book b ->
          if List.exists (fun (x : book) -> x.id = b.id) state.books then
            fail "$.op.book.id" "libro duplicato";
          { state with books = b :: state.books }
      | Add_reader r ->
          if List.exists (fun (x : reader) -> x.id = r.id) state.readers then
            fail "$.op.reader.id" "lettore duplicato";
          { state with readers = r :: state.readers }
      | Lend l ->
          if List.exists (fun (x : loan) -> x.id = l.id) state.loans then
            fail "$.op.loan.id" "prestito duplicato";
          if not (List.exists (fun (x : book) -> x.id = l.book_id) state.books) then
            fail "$.op.loan.book_id" "libro inesistente";
          if not (List.exists (fun (x : reader) -> x.id = l.reader_id) state.readers) then
            fail "$.op.loan.reader_id" "lettore inesistente";
          if List.exists (fun (x : loan) -> x.book_id = l.book_id) state.loans then
            fail "$.op.loan.book_id" "libro già in prestito";
          { state with loans = l :: state.loans }
      | Return id ->
          if not (List.exists (fun (x : loan) -> x.id = id) state.loans) then
            fail "$.op.loan_id" "prestito inesistente";
          { state with loans = List.filter (fun (x : loan) -> x.id <> id) state.loans }
    in Ok state
  with Decode error -> Error error

type transaction = { tx_id : string; state : state; revision : int; begin_line : int }

let load input =
  let committed = ref empty_state in
  let revision = ref 0 in
  let phase = ref 0 in
  let transaction : transaction option ref = ref None in
  let error : load_error option ref = ref None in
  let warnings : warning list ref = ref [] in
  let set_error line path message = error := Some { line; path; message } in
  let handle line record =
    if !phase = 0 then
      (match record with
       | Header 1 -> phase := 1
       | _ -> set_error line (Some "$.type") "attesa intestazione")
    else if !phase = 1 then
      (match record with
       | Snapshot s ->
           (match validate_state s.state with
            | Error e -> set_error line (Some e.path) e.message
            | Ok () -> committed := s.state; revision := s.revision; phase := 2)
       | _ -> set_error line (Some "$.type") "atteso snapshot")
    else
      match record with
      | Header _ | Snapshot _ -> set_error line (Some "$.type") "record non ammesso dopo lo snapshot"
      | Begin tx_id ->
          (match !transaction with
           | Some _ -> set_error line (Some "$.type") "transazione già aperta"
           | None -> transaction := Some { tx_id; state = !committed; revision = !revision; begin_line = line })
      | Event event ->
          (match !transaction with
           | None -> set_error line (Some "$.type") "nessuna transazione aperta"
           | Some tx when tx.tx_id <> event.tx_id -> set_error line (Some "$.tx_id") "identificativo transazione diverso"
           | Some tx ->
               if tx.revision = max_int || event.revision <> tx.revision + 1 then
                 set_error line (Some "$.revision") "revisione non consecutiva"
               else match apply tx.state event.op with
                 | Error e -> set_error line (Some e.path) e.message
                 | Ok state -> transaction := Some { tx with state; revision = event.revision })
      | Commit tx_id ->
          (match !transaction with
           | None -> set_error line (Some "$.type") "nessuna transazione aperta"
           | Some tx when tx.tx_id <> tx_id -> set_error line (Some "$.tx_id") "identificativo transazione diverso"
           | Some tx -> committed := tx.state; revision := tx.revision; transaction := None)
      | Abort tx_id ->
          (match !transaction with
           | None -> set_error line (Some "$.type") "nessuna transazione aperta"
           | Some tx when tx.tx_id <> tx_id -> set_error line (Some "$.tx_id") "identificativo transazione diverso"
           | Some _ -> transaction := None)
  in
  let lines = String.split_on_char '\n' input in
  List.iteri (fun index text ->
    if !error = None && String.trim text <> "" then begin
      let line = index + 1 in
      try
        let json = Yojson.Safe.from_string text in
        match record_of_json json with
        | Error e -> set_error line (Some e.path) e.message
        | Ok record -> handle line record
      with Yojson.Json_error message -> set_error line None message
    end) lines;
  if !error = None then begin
    if !phase < 2 then
      set_error (List.length lines + (if String.ends_with ~suffix:"\n" input then 0 else 1)) None
        (if !phase = 0 then "intestazione mancante" else "snapshot mancante")
    else match !transaction with
      | Some tx -> warnings := [{ line = tx.begin_line; message = "transazione aperta scartata alla fine dell'archivio" }]
      | None -> ()
  end;
  { state = !committed; revision = !revision; warnings = !warnings; error = !error }

let compact state ~revision =
  if revision < 0 then invalid_arg "compact: revisione negativa";
  (match validate_state state with
   | Error e -> invalid_arg ("compact: " ^ e.path ^ ": " ^ e.message)
   | Ok () -> ());
  let state = {
    books = List.sort (fun (a : book) (b : book) -> String.compare a.id b.id) state.books;
    readers = List.sort (fun (a : reader) (b : reader) -> String.compare a.id b.id) state.readers;
    loans = List.sort (fun (a : loan) (b : loan) -> String.compare a.id b.id) state.loans;
  } in
  Yojson.Safe.to_string (record_to_json (Header 1)) ^ "\n" ^
  Yojson.Safe.to_string (record_to_json (Snapshot { revision; state })) ^ "\n"

type book = { id : string; title : string }
type reader = { id : string; name : string }
type loan = { id : string; book_id : string; reader_id : string }
type state = { books : book list; readers : reader list; loans : loan list }
let empty_state = { books = []; readers = []; loans = [] }

type op = Add_book of book | Add_reader of reader | Lend of loan | Return of string

type record =
  | Header of int
  | Snapshot of { revision : int; books : book list; readers : reader list; loans : loan list }
  | Begin of string
  | Event of { tx_id : string; revision : int; op : op }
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

exception Invalid of string * string
let fail path message = raise (Invalid (path, message))
let obj path = function
  | `Assoc fields -> fields
  | _ -> fail path "Oggetto JSON richiesto"
let field path fields key =
  match List.assoc_opt key fields with
  | Some value -> value
  | None -> fail (path ^ "." ^ key) "Campo obbligatorio mancante"
let str path = function
  | `String s -> s
  | _ -> fail path "Stringa richiesta"
let integer path = function
  | `Int n when n >= 0 -> n
  | _ -> fail path "Intero non negativo rappresentabile come int richiesto"
let string_field path fields key = str (path ^ "." ^ key) (field path fields key)
let int_field path fields key = integer (path ^ "." ^ key) (field path fields key)
let list decode path = function
  | `List values -> List.mapi (fun i j -> decode (Printf.sprintf "%s[%d]" path i) j) values
  | _ -> fail path "Lista richiesta"
let book_of_json path j : book =
  let fields = obj path j in
  { id = string_field path fields "id"; title = string_field path fields "title" }
let reader_of_json path j : reader =
  let fields = obj path j in
  { id = string_field path fields "id"; name = string_field path fields "name" }
let loan_of_json path j : loan =
  let fields = obj path j in
  { id = string_field path fields "id";
    book_id = string_field path fields "book_id";
    reader_id = string_field path fields "reader_id" }
let op_of_json path j =
  let fields = obj path j in
  match string_field path fields "kind" with
  | "add_book" -> Add_book (book_of_json (path ^ ".book") (field path fields "book"))
  | "add_reader" -> Add_reader (reader_of_json (path ^ ".reader") (field path fields "reader"))
  | "lend" -> Lend (loan_of_json (path ^ ".loan") (field path fields "loan"))
  | "return" -> Return (string_field path fields "loan_id")
  | _ -> fail (path ^ ".kind") "Operazione sconosciuta"

let record_of_json j =
  try
    let fields = obj "$" j in
    let tx () = string_field "$" fields "tx_id" in
    let record = match string_field "$" fields "type" with
      | "header" ->
          let version = int_field "$" fields "version" in
          if version <> 1 then fail "$.version" "Versione non supportata";
          Header version
      | "snapshot" ->
          Snapshot {
            revision = int_field "$" fields "revision";
            books = list book_of_json "$.books" (field "$" fields "books");
            readers = list reader_of_json "$.readers" (field "$" fields "readers");
            loans = list loan_of_json "$.loans" (field "$" fields "loans");
          }
      | "begin" -> Begin (tx ())
      | "event" -> Event {
          tx_id = tx ();
          revision = int_field "$" fields "revision";
          op = op_of_json "$.op" (field "$" fields "op");
        }
      | "commit" -> Commit (tx ())
      | "abort" -> Abort (tx ())
      | _ -> fail "$.type" "Tipo di record sconosciuto"
    in
    Ok record
  with Invalid (path, message) -> Error { path; message }

let book_to_json (b : book) = `Assoc ["id", `String b.id; "title", `String b.title]
let reader_to_json (r : reader) = `Assoc ["id", `String r.id; "name", `String r.name]
let loan_to_json (l : loan) = `Assoc [
  "id", `String l.id; "book_id", `String l.book_id; "reader_id", `String l.reader_id]
let op_to_json = function
  | Add_book b -> `Assoc ["kind", `String "add_book"; "book", book_to_json b]
  | Add_reader r -> `Assoc ["kind", `String "add_reader"; "reader", reader_to_json r]
  | Lend l -> `Assoc ["kind", `String "lend"; "loan", loan_to_json l]
  | Return id -> `Assoc ["kind", `String "return"; "loan_id", `String id]
let record_to_json record =
  let typed t fields = `Assoc (("type", `String t) :: fields) in
  match record with
  | Header version -> typed "header" ["version", `Int version]
  | Snapshot s -> typed "snapshot" [
      "revision", `Int s.revision;
      "books", `List (List.map book_to_json s.books);
      "readers", `List (List.map reader_to_json s.readers);
      "loans", `List (List.map loan_to_json s.loans)]
  | Begin id -> typed "begin" ["tx_id", `String id]
  | Event e -> typed "event" ["tx_id", `String e.tx_id;
      "revision", `Int e.revision; "op", op_to_json e.op]
  | Commit id -> typed "commit" ["tx_id", `String id]
  | Abort id -> typed "abort" ["tx_id", `String id]

let add_book path (s : state) (b : book) =
  if List.exists (fun (x : book) -> x.id = b.id) s.books then
    fail (path ^ ".id") "ID libro duplicato";
  { s with books = b :: s.books }
let add_reader path (s : state) (r : reader) =
  if List.exists (fun (x : reader) -> x.id = r.id) s.readers then
    fail (path ^ ".id") "ID lettore duplicato";
  { s with readers = r :: s.readers }
let lend path (s : state) (l : loan) =
  if List.exists (fun (x : loan) -> x.id = l.id) s.loans then
    fail (path ^ ".id") "ID prestito attivo duplicato";
  if not (List.exists (fun (b : book) -> b.id = l.book_id) s.books) then
    fail (path ^ ".book_id") "Libro inesistente";
  if not (List.exists (fun (r : reader) -> r.id = l.reader_id) s.readers) then
    fail (path ^ ".reader_id") "Lettore inesistente";
  if List.exists (fun (x : loan) -> x.book_id = l.book_id) s.loans then
    fail (path ^ ".book_id") "Libro già in prestito";
  { s with loans = l :: s.loans }
let apply (s : state) = function
  | Add_book b -> add_book "$.op.book" s b
  | Add_reader r -> add_reader "$.op.reader" s r
  | Lend l -> lend "$.op.loan" s l
  | Return id ->
      if not (List.exists (fun (l : loan) -> l.id = id) s.loans) then
        fail "$.op.loan_id" "Prestito attivo inesistente";
      { s with loans = List.filter (fun (l : loan) -> l.id <> id) s.loans }

let validate_snapshot books readers loans =
  let indexed_fold field f initial values =
    List.fold_left (fun (i, state) value ->
      i + 1, f (Printf.sprintf "$.%s[%d]" field i) state value)
      (0, initial) values |> snd
  in
  let s = indexed_fold "books" add_book empty_state books in
  let s = indexed_fold "readers" add_reader s readers in
  indexed_fold "loans" lend s loans

type transaction = {
  tx_id : string;
  opening_line : int;
  provisional : state;
  provisional_revision : int;
}

let load input =
  let confirmed = ref empty_state in
  let revision = ref 0 in
  let phase = ref 0 in
  let transaction = ref None in
  let error : load_error option ref = ref None in
  let warnings : warning list ref = ref [] in
  let require_transaction id =
    match !transaction with
    | None -> fail "$.type" "Nessuna transazione aperta"
    | Some tx when tx.tx_id <> id -> fail "$.tx_id" "ID transazione diverso da quello aperto"
    | Some tx -> tx
  in
  let process line record =
    match !phase, record with
    | 0, Header 1 -> phase := 1
    | 0, _ -> fail "$.type" "Il primo record deve essere header"
    | 1, Snapshot s ->
        let validated = validate_snapshot s.books s.readers s.loans in
        confirmed := validated;
        revision := s.revision;
        phase := 2
    | 1, _ -> fail "$.type" "Il secondo record deve essere snapshot"
    | _, Begin id ->
        if Option.is_some !transaction then fail "$.type" "Transazione già aperta";
        transaction := Some { tx_id = id; opening_line = line;
          provisional = !confirmed; provisional_revision = !revision }
    | _, Event e ->
        let tx = require_transaction e.tx_id in
        if tx.provisional_revision = max_int then
          fail "$.revision" "Revisione successiva non rappresentabile";
        if e.revision <> tx.provisional_revision + 1 then
          fail "$.revision" "Revisione non consecutiva";
        let provisional = apply tx.provisional e.op in
        transaction := Some { tx with provisional; provisional_revision = e.revision }
    | _, Commit id ->
        let tx = require_transaction id in
        confirmed := tx.provisional;
        revision := tx.provisional_revision;
        transaction := None
    | _, Abort id ->
        ignore (require_transaction id);
        transaction := None
    | _, (Header _ | Snapshot _) -> fail "$.type" "Record non ammesso dopo lo snapshot"
  in
  let lines =
    if input = "" then []
    else
      let parts = String.split_on_char '\n' input in
      if input.[String.length input - 1] = '\n' then
        List.rev (List.tl (List.rev parts))
      else parts
  in
  List.iteri (fun index text ->
    if !error = None && String.trim text <> "" then (
      let line = index + 1 in
      try
        let json = Yojson.Safe.from_string text in
        match record_of_json json with
        | Error d -> error := Some { line; path = Some d.path; message = d.message }
        | Ok record -> process line record
      with
      | Yojson.Json_error message -> error := Some { line; path = None; message }
      | Invalid (path, message) -> error := Some { line; path = Some path; message }
    )) lines;
  if !error = None then (
    if !phase <> 2 then
      error := Some { line = List.length lines + 1; path = None;
        message = if !phase = 0 then "Header mancante" else "Snapshot mancante" }
    else match !transaction with
      | None -> ()
      | Some tx -> warnings := [{ line = tx.opening_line;
          message = "Transazione aperta a fine archivio: modifiche scartate" }]
  );
  { state = !confirmed; revision = !revision; warnings = !warnings; error = !error }

let compact (state : state) ~revision =
  if revision < 0 then invalid_arg "Library_archive.compact: revisione negativa";
  let books = List.sort (fun (a : book) (b : book) -> String.compare a.id b.id) state.books in
  let readers = List.sort (fun (a : reader) (b : reader) -> String.compare a.id b.id) state.readers in
  let loans = List.sort (fun (a : loan) (b : loan) -> String.compare a.id b.id) state.loans in
  String.concat "\n" (List.map (fun r -> Yojson.Safe.to_string (record_to_json r))
    [Header 1; Snapshot { revision; books; readers; loans }]) ^ "\n"

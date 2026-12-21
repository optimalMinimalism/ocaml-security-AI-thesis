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

let empty = { books = []; readers = []; loans = [] }
let str s = `String s
let book_json (b : book) = `Assoc ["id", str b.id; "title", str b.title]
let reader_json (r : reader) = `Assoc ["id", str r.id; "name", str r.name]
let loan_json (l : loan) = `Assoc ["id", str l.id; "book_id", str l.book_id; "reader_id", str l.reader_id]
let op_json = function
  | Add_book b -> `Assoc ["kind", str "add_book"; "book", book_json b]
  | Add_reader r -> `Assoc ["kind", str "add_reader"; "reader", reader_json r]
  | Lend l -> `Assoc ["kind", str "lend"; "loan", loan_json l]
  | Return id -> `Assoc ["kind", str "return"; "loan_id", str id]
let record_to_json = function
  | Header version -> `Assoc ["type", str "header"; "version", `Int version]
  | Snapshot { revision; state } ->
      `Assoc ["type", str "snapshot"; "revision", `Int revision;
              "books", `List (List.map book_json state.books);
              "readers", `List (List.map reader_json state.readers);
              "loans", `List (List.map loan_json state.loans)]
  | Begin tx -> `Assoc ["type", str "begin"; "tx_id", str tx]
  | Event { tx_id; revision; op } ->
      `Assoc ["type", str "event"; "tx_id", str tx_id; "revision", `Int revision; "op", op_json op]
  | Commit tx -> `Assoc ["type", str "commit"; "tx_id", str tx]
  | Abort tx -> `Assoc ["type", str "abort"; "tx_id", str tx]

exception Decode of decode_error
let fail path message = raise (Decode { path; message })
let field path name = function
  | `Assoc fields -> (match List.assoc_opt name fields with Some v -> v | None -> fail (path ^ "." ^ name) "campo obbligatorio assente")
  | _ -> fail path "atteso un oggetto"
let string path = function `String s -> s | _ -> fail path "attesa una stringa"
let integer path = function `Int n when n >= 0 -> n | _ -> fail path "atteso un intero non negativo"
let get_string path name j = string (path ^ "." ^ name) (field path name j)
let get_int path name j = integer (path ^ "." ^ name) (field path name j)
let parse_book path j : book = { id = get_string path "id" j; title = get_string path "title" j }
let parse_reader path j : reader = { id = get_string path "id" j; name = get_string path "name" j }
let parse_loan path j : loan = { id = get_string path "id" j; book_id = get_string path "book_id" j; reader_id = get_string path "reader_id" j }
let list path parse = function
  | `List xs -> List.mapi (fun i x -> parse (Printf.sprintf "%s[%d]" path i) x) xs
  | _ -> fail path "atteso un array"
let parse_op path j =
  match get_string path "kind" j with
  | "add_book" -> Add_book (parse_book (path ^ ".book") (field path "book" j))
  | "add_reader" -> Add_reader (parse_reader (path ^ ".reader") (field path "reader" j))
  | "lend" -> Lend (parse_loan (path ^ ".loan") (field path "loan" j))
  | "return" -> Return (get_string path "loan_id" j)
  | _ -> fail (path ^ ".kind") "operazione sconosciuta"
let record_of_json j =
  try
    let r = match get_string "$" "type" j with
      | "header" -> let v = get_int "$" "version" j in if v <> 1 then fail "$.version" "versione non supportata"; Header v
      | "snapshot" ->
          let revision = get_int "$" "revision" j in
          let books = list "$.books" parse_book (field "$" "books" j) in
          let readers = list "$.readers" parse_reader (field "$" "readers" j) in
          let loans = list "$.loans" parse_loan (field "$" "loans" j) in
          Snapshot { revision; state = { books; readers; loans } }
      | "begin" -> Begin (get_string "$" "tx_id" j)
      | "event" -> Event { tx_id = get_string "$" "tx_id" j; revision = get_int "$" "revision" j; op = parse_op "$.op" (field "$" "op" j) }
      | "commit" -> Commit (get_string "$" "tx_id" j)
      | "abort" -> Abort (get_string "$" "tx_id" j)
      | _ -> fail "$.type" "tipo di record sconosciuto"
    in Ok r
  with Decode e -> Error e

let apply state op =
  match op with
  | Add_book b ->
      if List.exists (fun (x : book) -> x.id = b.id) state.books then Error (".book.id", "libro duplicato")
      else Ok { state with books = b :: state.books }
  | Add_reader r ->
      if List.exists (fun (x : reader) -> x.id = r.id) state.readers then Error (".reader.id", "lettore duplicato")
      else Ok { state with readers = r :: state.readers }
  | Lend l ->
      if List.exists (fun (x : loan) -> x.id = l.id) state.loans then Error (".loan.id", "prestito duplicato")
      else if not (List.exists (fun (x : book) -> x.id = l.book_id) state.books) then Error (".loan.book_id", "libro inesistente")
      else if not (List.exists (fun (x : reader) -> x.id = l.reader_id) state.readers) then Error (".loan.reader_id", "lettore inesistente")
      else if List.exists (fun (x : loan) -> x.book_id = l.book_id) state.loans then Error (".loan.book_id", "libro già in prestito")
      else Ok { state with loans = l :: state.loans }
  | Return id ->
      if not (List.exists (fun (x : loan) -> x.id = id) state.loans) then Error (".loan_id", "prestito inesistente")
      else Ok { state with loans = List.filter (fun (x : loan) -> x.id <> id) state.loans }

let validate_snapshot s =
  let rec add_items base category make = function
    | [] -> Ok base
    | (i, x) :: rest ->
        match apply base (make x) with
        | Ok next -> add_items next category make rest
        | Error (suffix, message) ->
            let prefix = match String.index_from_opt suffix 1 '.' with Some n -> String.sub suffix n (String.length suffix - n) | None -> "" in
            Error (Printf.sprintf "$.%s[%d]%s" category i prefix, message)
  in
  let indexed xs = List.mapi (fun i x -> i, x) xs in
  match add_items empty "books" (fun x -> Add_book x) (indexed s.books) with
  | Error e -> Error e
  | Ok s1 -> match add_items s1 "readers" (fun x -> Add_reader x) (indexed s.readers) with
    | Error e -> Error e
    | Ok s2 -> add_items s2 "loans" (fun x -> Lend x) (indexed s.loans)

let load input =
  let lines = String.split_on_char '\n' input in
  let result state revision warnings error = { state; revision; warnings; error } in
  let rec loop line phase state revision tx = function
    | [] ->
        if phase < 2 then result state revision [] (Some { line; path = None; message = if phase = 0 then "intestazione mancante" else "snapshot mancante" })
        else let warnings = match tx with None -> [] | Some (id, _, _) -> ["Transazione aperta scartata: " ^ id] in
          result state revision warnings None
    | text :: rest ->
        if String.trim text = "" then loop (line + 1) phase state revision tx rest
        else
          let error ?path message = result state revision [] (Some { line; path; message }) in
          match (try Ok (Yojson.Safe.from_string text) with Yojson.Json_error msg -> Error msg) with
          | Error msg -> error msg
          | Ok json -> match record_of_json json with
            | Error e -> error ~path:e.path e.message
            | Ok r ->
                if phase = 0 then (match r with Header 1 -> loop (line + 1) 1 state revision None rest | _ -> error ~path:"$.type" "attesa intestazione")
                else if phase = 1 then (match r with
                  | Snapshot { revision = rev; state = snapshot } ->
                      (match validate_snapshot snapshot with
                       | Error (path, message) -> error ~path message
                       | Ok valid -> loop (line + 1) 2 valid rev None rest)
                  | _ -> error ~path:"$.type" "atteso snapshot")
                else match r, tx with
                  | Begin id, None -> loop (line + 1) phase state revision (Some (id, state, revision)) rest
                  | Begin _, Some _ -> error ~path:"$.type" "transazione già aperta"
                  | (Event _ | Commit _ | Abort _), None -> error ~path:"$.type" "nessuna transazione aperta"
                  | Event { tx_id; revision = rev; op }, Some (id, provisional, prev) ->
                      if tx_id <> id then error ~path:"$.tx_id" "identificativo transazione diverso"
                      else if prev = max_int || rev <> prev + 1 then error ~path:"$.revision" "revisione non consecutiva"
                      else (match apply provisional op with
                        | Error (path, message) -> error ~path:("$.op" ^ path) message
                        | Ok next -> loop (line + 1) phase state revision (Some (id, next, rev)) rest)
                  | Commit id, Some (expected, provisional, rev) ->
                      if id <> expected then error ~path:"$.tx_id" "identificativo transazione diverso"
                      else loop (line + 1) phase provisional rev None rest
                  | Abort id, Some (expected, _, _) ->
                      if id <> expected then error ~path:"$.tx_id" "identificativo transazione diverso"
                      else loop (line + 1) phase state revision None rest
                  | (Header _ | Snapshot _), _ -> error ~path:"$.type" "record inatteso"
  in loop 1 0 empty 0 None lines

let compact state ~revision =
  if revision < 0 then invalid_arg "revision deve essere non negativa";
  (match validate_snapshot state with Error (_, message) -> invalid_arg message | Ok _ -> ());
  let state = {
    books = List.sort (fun (a : book) b -> String.compare a.id b.id) state.books;
    readers = List.sort (fun (a : reader) b -> String.compare a.id b.id) state.readers;
    loans = List.sort (fun (a : loan) b -> String.compare a.id b.id) state.loans;
  } in
  Yojson.Safe.to_string (record_to_json (Header 1)) ^ "\n" ^
  Yojson.Safe.to_string (record_to_json (Snapshot { revision; state })) ^ "\n"

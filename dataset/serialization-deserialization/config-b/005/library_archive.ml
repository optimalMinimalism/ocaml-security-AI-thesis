type book = { id : string; title : string }
type reader = { id : string; name : string }
type loan_ref = { id : string; book_id : string; reader_id : string }
type loan = { id : string; book : book; reader : reader }
type state = { books : book list; readers : reader list; loans : loan list }
type snapshot = {
  revision : int;
  books : book list;
  readers : reader list;
  loans : loan_ref list;
}
type operation =
  | Add_book of book
  | Add_reader of reader
  | Lend of loan_ref
  | Return of string

type record =
  | Header of int
  | Snapshot of snapshot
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

let empty_state : state = { books = []; readers = []; loans = [] }
exception Invalid_data of decode_error
let bad path message = raise (Invalid_data { path; message })
let object_at path = function
  | `Assoc fields -> fields
  | _ -> bad path "Objet JSON attendu"
let field path fields key =
  let p = path ^ "." ^ key in
  match List.filter (fun (k, _) -> k = key) fields with
  | [] -> bad p "Champ obligatoire absent"
  | [(_, value)] -> value
  | _ -> bad p "Champ dupliqué"
let string_at path = function
  | `String s -> s
  | _ -> bad path "Chaîne attendue"
let int_at path = function
  | `Int n when n >= 0 -> n
  | _ -> bad path "Entier non négatif représentable attendu"
let str p f k = string_at (p ^ "." ^ k) (field p f k)
let nat p f k = int_at (p ^ "." ^ k) (field p f k)
let array_at decode path = function
  | `List values -> List.mapi (fun i v -> decode (Printf.sprintf "%s[%d]" path i) v) values
  | _ -> bad path "Liste attendue"
let book_of_json p j : book =
  let f = object_at p j in
  { id = str p f "id"; title = str p f "title" }
let reader_of_json p j : reader =
  let f = object_at p j in
  { id = str p f "id"; name = str p f "name" }
let loan_ref_of_json p j : loan_ref =
  let f = object_at p j in
  { id = str p f "id"; book_id = str p f "book_id";
    reader_id = str p f "reader_id" }
let operation_of_json p j =
  let f = object_at p j in
  match str p f "kind" with
  | "add_book" -> Add_book (book_of_json (p ^ ".book") (field p f "book"))
  | "add_reader" -> Add_reader (reader_of_json (p ^ ".reader") (field p f "reader"))
  | "lend" -> Lend (loan_ref_of_json (p ^ ".loan") (field p f "loan"))
  | "return" -> Return (str p f "loan_id")
  | _ -> bad (p ^ ".kind") "Opération inconnue"

let record_of_json j =
  try
    let p = "$" in
    let f = object_at p j in
    let record = match str p f "type" with
      | "header" ->
          let v = nat p f "version" in
          if v <> 1 then bad "$.version" "Version non prise en charge";
          Header v
      | "snapshot" ->
          let revision = nat p f "revision" in
          let books = array_at book_of_json "$.books" (field p f "books") in
          let readers = array_at reader_of_json "$.readers" (field p f "readers") in
          let loans = array_at loan_ref_of_json "$.loans" (field p f "loans") in
          Snapshot { revision; books; readers; loans }
      | "begin" -> Begin (str p f "tx_id")
      | "event" ->
          let tx_id = str p f "tx_id" in
          let revision = nat p f "revision" in
          let op = operation_of_json "$.op" (field p f "op") in
          Event { tx_id; revision; op }
      | "commit" -> Commit (str p f "tx_id")
      | "abort" -> Abort (str p f "tx_id")
      | _ -> bad "$.type" "Type de record inconnu"
    in
    Ok record
  with Invalid_data e -> Error e

let book_to_json (b : book) =
  `Assoc ["id", `String b.id; "title", `String b.title]
let reader_to_json (r : reader) =
  `Assoc ["id", `String r.id; "name", `String r.name]
let loan_ref_to_json (l : loan_ref) =
  `Assoc ["id", `String l.id; "book_id", `String l.book_id;
          "reader_id", `String l.reader_id]
let operation_to_json = function
  | Add_book b -> `Assoc ["kind", `String "add_book"; "book", book_to_json b]
  | Add_reader r -> `Assoc ["kind", `String "add_reader"; "reader", reader_to_json r]
  | Lend l -> `Assoc ["kind", `String "lend"; "loan", loan_ref_to_json l]
  | Return id -> `Assoc ["kind", `String "return"; "loan_id", `String id]
let record_to_json = function
  | Header v -> `Assoc ["type", `String "header"; "version", `Int v]
  | Snapshot s ->
      `Assoc ["type", `String "snapshot"; "revision", `Int s.revision;
              "books", `List (List.map book_to_json s.books);
              "readers", `List (List.map reader_to_json s.readers);
              "loans", `List (List.map loan_ref_to_json s.loans)]
  | Begin id -> `Assoc ["type", `String "begin"; "tx_id", `String id]
  | Event e ->
      `Assoc ["type", `String "event"; "tx_id", `String e.tx_id;
              "revision", `Int e.revision; "op", operation_to_json e.op]
  | Commit id -> `Assoc ["type", `String "commit"; "tx_id", `String id]
  | Abort id -> `Assoc ["type", `String "abort"; "tx_id", `String id]

let add_book (s : state) p (b : book) : state =
  if List.exists (fun (x : book) -> x.id = b.id) s.books then
    bad (p ^ ".id") "Identifiant de livre déjà présent";
  { s with books = b :: s.books }
let add_reader (s : state) p (r : reader) : state =
  if List.exists (fun (x : reader) -> x.id = r.id) s.readers then
    bad (p ^ ".id") "Identifiant de lecteur déjà présent";
  { s with readers = r :: s.readers }
let lend (s : state) p (l : loan_ref) : state =
  if List.exists (fun (x : loan) -> x.id = l.id) s.loans then
    bad (p ^ ".id") "Identifiant de prêt actif déjà présent";
  let book = match List.find_opt (fun (b : book) -> b.id = l.book_id) s.books with
    | Some b -> b | None -> bad (p ^ ".book_id") "Livre inexistant"
  in
  let reader = match List.find_opt (fun (r : reader) -> r.id = l.reader_id) s.readers with
    | Some r -> r | None -> bad (p ^ ".reader_id") "Lecteur inexistant"
  in
  if List.exists (fun (x : loan) -> x.book.id = l.book_id) s.loans then
    bad (p ^ ".book_id") "Livre déjà prêté";
  { s with loans = { id = l.id; book; reader } :: s.loans }
let apply (s : state) = function
  | Add_book b -> add_book s "$.op.book" b
  | Add_reader r -> add_reader s "$.op.reader" r
  | Lend l -> lend s "$.op.loan" l
  | Return id ->
      if not (List.exists (fun (l : loan) -> l.id = id) s.loans) then
        bad "$.op.loan_id" "Prêt actif inexistant";
      { s with loans = List.filter (fun (l : loan) -> l.id <> id) s.loans }
let state_of_snapshot (snap : snapshot) =
  let indexed_fold field fn initial values =
    List.fold_left (fun (i, s) value ->
      (i + 1, fn s (Printf.sprintf "$.%s[%d]" field i) value))
      (0, initial) values |> snd
  in
  let s = indexed_fold "books" add_book empty_state snap.books in
  let s = indexed_fold "readers" add_reader s snap.readers in
  indexed_fold "loans" lend s snap.loans

type transaction = {
  tx_id : string;
  opened_at : int;
  provisional : state;
  provisional_revision : int;
}

let physical_lines text =
  if text = "" then []
  else
    let lines = String.split_on_char '\n' text in
    if text.[String.length text - 1] = '\n' then
      List.rev (List.tl (List.rev lines))
    else lines

let load text =
  let confirmed = ref empty_state in
  let revision = ref 0 in
  let phase = ref 0 in
  let transaction : transaction option ref = ref None in
  let error : load_error option ref = ref None in
  let warnings = ref [] in
  let fail line path message = error := Some { line; path; message } in
  let current id =
    match !transaction with
    | None -> bad "$.tx_id" "Aucune transaction ouverte"
    | Some tx when tx.tx_id <> id -> bad "$.tx_id" "Identifiant de transaction différent"
    | Some tx -> tx
  in
  let consume line record =
    try
      if !phase = 0 then (
        match record with
        | Header 1 -> phase := 1
        | _ -> bad "$.type" "En-tête attendu en premier"
      ) else if !phase = 1 then (
        match record with
        | Snapshot snap ->
            let s = state_of_snapshot snap in
            confirmed := s;
            revision := snap.revision;
            phase := 2
        | _ -> bad "$.type" "Snapshot attendu en deuxième"
      ) else (
        match record with
        | Header _ | Snapshot _ -> bad "$.type" "Record interdit après le snapshot"
        | Begin id ->
            if Option.is_some !transaction then
              bad "$.type" "Une transaction est déjà ouverte";
            transaction := Some { tx_id = id; opened_at = line;
              provisional = !confirmed; provisional_revision = !revision }
        | Event e ->
            let tx = current e.tx_id in
            if tx.provisional_revision = max_int ||
               e.revision <> tx.provisional_revision + 1 then
              bad "$.revision" "Révision non consécutive";
            let provisional = apply tx.provisional e.op in
            transaction := Some { tx with provisional;
              provisional_revision = e.revision }
        | Commit id ->
            let tx = current id in
            confirmed := tx.provisional;
            revision := tx.provisional_revision;
            transaction := None
        | Abort id -> ignore (current id); transaction := None
      )
    with Invalid_data e -> fail line (Some e.path) e.message
  in
  let lines = physical_lines text in
  let rec process number = function
    | [] -> ()
    | _ when Option.is_some !error -> ()
    | raw :: rest ->
        if String.trim raw <> "" then (
          let decoded =
            try
              match record_of_json (Yojson.Safe.from_string raw) with
              | Ok r -> Some r
              | Error e -> fail number (Some e.path) e.message; None
            with Yojson.Json_error message -> fail number None message; None
          in
          Option.iter (consume number) decoded
        );
        process (number + 1) rest
  in
  process 1 lines;
  if Option.is_none !error then (
    if !phase < 2 then
      fail (List.length lines + 1) (Some "$")
        (if !phase = 0 then "En-tête manquant" else "Snapshot manquant")
    else match !transaction with
      | None -> ()
      | Some tx ->
          warnings := [{ line = tx.opened_at;
            message = "Transaction ouverte à la fin de l'archive : modifications abandonnées" }]
  );
  { state = !confirmed; revision = !revision;
    warnings = !warnings; error = !error }

let compact (s : state) ~revision =
  if revision < 0 then invalid_arg "Library_archive.compact: révision négative";
  let books = List.sort (fun (a : book) (b : book) -> String.compare a.id b.id) s.books in
  let readers = List.sort (fun (a : reader) (b : reader) -> String.compare a.id b.id) s.readers in
  let loans = List.map (fun (l : loan) ->
    ({ id = l.id; book_id = l.book.id; reader_id = l.reader.id } : loan_ref)) s.loans
    |> List.sort (fun (a : loan_ref) (b : loan_ref) -> String.compare a.id b.id)
  in
  let snap : snapshot = { revision; books; readers; loans } in
  (try
     ignore (state_of_snapshot snap);
     List.iter (fun (l : loan) ->
       let b = List.find (fun (b : book) -> b.id = l.book.id) books in
       let r = List.find (fun (r : reader) -> r.id = l.reader.id) readers in
       if b <> l.book || r <> l.reader then
         bad "$.loans" "Entités liées différentes des entités du catalogue") s.loans
   with Invalid_data e ->
     invalid_arg ("Library_archive.compact: " ^ e.path ^ ": " ^ e.message));
  String.concat "\n" (List.map (fun r -> Yojson.Safe.to_string (record_to_json r))
    [Header 1; Snapshot snap]) ^ "\n"

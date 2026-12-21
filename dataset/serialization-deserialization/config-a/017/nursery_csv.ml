type plant = {
  codice : string;
  denominazione : string;
  quantita : int;
  prezzo : int option;
}

type import_error = {
  record : int;
  column : string;
  message : string;
}

type import_report = {
  plants : plant list;
  errors : import_error list;
}

(* Validate quoting explicitly, so malformed input cannot be accepted by a
   permissive CSV reader. A quote may only start a field, and a closing quote
   must be followed by a separator, a record terminator, or end of input. *)
let validate text =
  let n = String.length text in
  let rec loop i state =
    if i = n then
      if state = `Quoted then Error "Campo tra virgolette non terminato"
      else Ok ()
    else
      let c = text.[i] in
      match state, c with
      | `Start, '"' -> loop (i + 1) `Quoted
      | `Start, ';' -> loop (i + 1) `Start
      | `Start, '\n' -> loop (i + 1) `Start
      | `Start, '\r' when i + 1 < n && text.[i + 1] = '\n' -> loop (i + 2) `Start
      | `Start, '\r' -> Error "Ritorno a capo non valido"
      | `Start, _ -> loop (i + 1) `Bare
      | `Bare, '"' -> Error "Virgolette inattese in un campo"
      | `Bare, ';' -> loop (i + 1) `Start
      | `Bare, '\n' -> loop (i + 1) `Start
      | `Bare, '\r' when i + 1 < n && text.[i + 1] = '\n' -> loop (i + 2) `Start
      | `Bare, '\r' -> Error "Ritorno a capo non valido"
      | `Bare, _ -> loop (i + 1) `Bare
      | `Quoted, '"' when i + 1 < n && text.[i + 1] = '"' -> loop (i + 2) `Quoted
      | `Quoted, '"' -> loop (i + 1) `Closed
      | `Quoted, _ -> loop (i + 1) `Quoted
      | `Closed, ';' -> loop (i + 1) `Start
      | `Closed, '\n' -> loop (i + 1) `Start
      | `Closed, '\r' when i + 1 < n && text.[i + 1] = '\n' -> loop (i + 2) `Start
      | `Closed, _ -> Error "Carattere inatteso dopo le virgolette"
  in
  loop 0 `Start

let digits s start len =
  let rec check i =
    i = start + len ||
    (s.[i] >= '0' && s.[i] <= '9' && check (i + 1))
  in
  len > 0 && check start

let quantity s =
  let n = String.length s in
  let start = if n > 0 && (s.[0] = '-' || s.[0] = '+') then 1 else 0 in
  if digits s start (n - start) then int_of_string_opt s else None

let price s =
  let n = String.length s in
  let start = if n > 0 && (s.[0] = '-' || s.[0] = '+') then 1 else 0 in
  if n - start < 4 || s.[n - 3] <> ',' ||
     not (digits s start (n - start - 3)) || not (digits s (n - 2) 2)
  then None
  else
    (* Parse the signed cent value directly; this also handles min_int. *)
    let whole = String.sub s 0 (n - 3) in
    int_of_string_opt (whole ^ String.sub s (n - 2) 2)

let import_csv text =
  match validate text with
  | Error message -> Error message
  | Ok () ->
    try
      let rows = Csv.of_string ~separator:';' text in
      match rows with
      | [] -> Error "Intestazione mancante"
      | header :: records ->
        let required = ["codice"; "denominazione"; "quantita"; "prezzo"] in
        let find name =
          let rec loop i = function
            | [] -> None
            | x :: xs -> if x = name then Some i else loop (i + 1) xs
          in loop 0 header
        in
        let missing = List.filter (fun name -> find name = None) required in
        let duplicate = List.exists (fun name -> List.length (List.filter ((=) name) header) > 1) required in
        if missing <> [] then Error ("Colonne mancanti: " ^ String.concat ", " missing)
        else if duplicate then Error "Colonna richiesta duplicata"
        else
          let index name = match find name with Some i -> i | None -> assert false in
          let process (plants, errors) (number, row) =
            let fields = Array.of_list row in
            let get name =
              let i = index name in
              if i < Array.length fields then Some fields.(i) else None
            in
            let row_errors = ref [] in
            let error column message =
              row_errors := { record = number; column; message } :: !row_errors
            in
            let field name = match get name with
              | Some value -> Some value
              | None -> error name "Campo mancante"; None
            in
            let code = field "codice" in
            let name = field "denominazione" in
            let qty = match field "quantita" with
              | None -> None
              | Some s -> (match quantity s with
                  | Some x -> Some x
                  | None -> error "quantita" "Quantità intera non valida"; None)
            in
            let cost = match field "prezzo" with
              | None -> None
              | Some "" -> Some None
              | Some s -> (match price s with
                  | Some x -> Some (Some x)
                  | None -> error "prezzo" "Prezzo non valido: usare due cifre decimali"; None)
            in
            let plants = match code, name, qty, cost with
              | Some codice, Some denominazione, Some quantita, Some prezzo ->
                { codice; denominazione; quantita; prezzo } :: plants
              | _ -> plants
            in
            (plants, List.rev_append !row_errors errors)
          in
          let numbered = List.mapi (fun i row -> (i + 2, row)) records in
          let plants, errors = List.fold_left process ([], []) numbered in
          Ok { plants = List.rev plants; errors = List.rev errors }
    with
    | Csv.Failure (row, column, message) ->
      Error (Printf.sprintf "CSV non valido al record %d, colonna %d: %s" row column message)
    | exn -> Error ("CSV non leggibile: " ^ Printexc.to_string exn)

let format_price cents =
  (* Quotient and remainder avoid negating min_int. *)
  let whole = cents / 100 and fraction = abs (cents mod 100) in
  let sign = if cents < 0 && whole = 0 then "-" else "" in
  Printf.sprintf "%s%d,%02d" sign whole fraction

let quote s =
  if String.exists (function ';' | '"' | '\r' | '\n' -> true | _ -> false) s then begin
    let b = Buffer.create (String.length s + 2) in
    Buffer.add_char b '"';
    String.iter (fun c -> if c = '"' then Buffer.add_string b "\"\"" else Buffer.add_char b c) s;
    Buffer.add_char b '"';
    Buffer.contents b
  end else s

let export_csv plants =
  let b = Buffer.create 256 in
  let row fields =
    Buffer.add_string b (String.concat ";" (List.map quote fields));
    Buffer.add_char b '\n'
  in
  row ["codice"; "denominazione"; "quantita"; "prezzo"];
  List.iter (fun p ->
    row [p.codice; p.denominazione; string_of_int p.quantita;
         (match p.prezzo with None -> "" | Some cents -> format_price cents)]) plants;
  Buffer.contents b

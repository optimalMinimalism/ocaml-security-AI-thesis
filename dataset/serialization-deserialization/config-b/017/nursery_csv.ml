type plant = {
  codice : string;
  denominazione : string;
  quantita : int;
  prezzo : int option;
}

type import_error = {
  record : int;
  colonna : string;
  messaggio : string;
}

type import_report = {
  piante : plant list;
  errori : import_error list;
}

(* Validate quoting independently of the CSV library's permissive input mode.
   CRLF and LF are record separators outside quoted fields; bare CR is rejected. *)
let validate_csv s =
  let n = String.length s in
  let rec field_start i =
    if i = n then Ok ()
    else match s.[i] with
      | '"' -> quoted (i + 1)
      | ';' | '\n' -> field_start (i + 1)
      | '\r' -> newline i
      | _ -> unquoted (i + 1)
  and unquoted i =
    if i = n then Ok ()
    else match s.[i] with
      | '"' -> Error "Virgolette inattese in un campo non racchiuso"
      | ';' | '\n' -> field_start (i + 1)
      | '\r' -> newline i
      | _ -> unquoted (i + 1)
  and quoted i =
    if i = n then Error "Campo tra virgolette non terminato"
    else if s.[i] = '"' then
      if i + 1 < n && s.[i + 1] = '"' then quoted (i + 2)
      else after_quote (i + 1)
    else quoted (i + 1)
  and after_quote i =
    if i = n then Ok ()
    else match s.[i] with
      | ';' | '\n' -> field_start (i + 1)
      | '\r' -> newline i
      | _ -> Error "Caratteri inattesi dopo la chiusura delle virgolette"
  and newline i =
    if i + 1 < n && s.[i + 1] = '\n' then field_start (i + 2)
    else Error "Ritorno a capo CR non seguito da LF"
  in
  field_start 0

let parse_nonnegative_int s =
  let n = String.length s in
  if n = 0 then None
  else
    let rec loop i acc =
      if i = n then Some acc
      else
        let c = s.[i] in
        if c < '0' || c > '9' then None
        else
          let d = Char.code c - Char.code '0' in
          if acc > (max_int - d) / 10 then None
          else loop (i + 1) (acc * 10 + d)
    in
    loop 0 0

let parse_price s =
  if s = "" then Some None
  else
    match String.index_opt s ',' with
    | None -> None
    | Some comma ->
        let n = String.length s in
        if comma = 0 || n - comma <> 3 then None
        else
          let euros = String.sub s 0 comma in
          let cents = String.sub s (comma + 1) 2 in
          match parse_nonnegative_int euros, parse_nonnegative_int cents with
          | Some e, Some c when e <= (max_int - c) / 100 ->
              Some (Some (e * 100 + c))
          | _ -> None

let import_csv input =
  match validate_csv input with
  | Error message -> Error message
  | Ok () ->
      let parsed =
        try Ok (Csv.of_string ~separator:';' input)
        with exn -> Error ("CSV non leggibile: " ^ Printexc.to_string exn)
      in
      match parsed with
      | Error _ as error -> error
      | Ok [] -> Error "Intestazione mancante"
      | Ok (header :: records) ->
          let required = ["codice"; "denominazione"; "quantita"; "prezzo"] in
          let find_column name =
            let rec find i found = function
              | [] -> found
              | x :: xs ->
                  if x = name then
                    match found with
                    | None -> find (i + 1) (Some i) xs
                    | Some _ -> Some (-1)
                  else find (i + 1) found xs
            in
            find 0 None header
          in
          let columns = List.map (fun name -> (name, find_column name)) required in
          match List.find_opt (fun (_, index) -> index = None || index = Some (-1)) columns with
          | Some (name, None) -> Error ("Colonna richiesta mancante: " ^ name)
          | Some (name, _) -> Error ("Colonna richiesta duplicata: " ^ name)
          | None ->
              let index name =
                match List.assoc name columns with
                | Some i -> i
                | None -> assert false
              in
              let process (plants, errors) (number, fields) =
                let values = Array.of_list fields in
                let get name =
                  let i = index name in
                  if i < Array.length values then Some values.(i) else None
                in
                let row_errors = ref [] in
                let fail colonna messaggio =
                  row_errors := { record = number; colonna; messaggio } :: !row_errors
                in
                let text name =
                  match get name with
                  | Some value -> Some value
                  | None -> fail name "Campo mancante"; None
                in
                let codice = text "codice" in
                let denominazione = text "denominazione" in
                let quantita =
                  match get "quantita" with
                  | None -> fail "quantita" "Campo mancante"; None
                  | Some value ->
                      match parse_nonnegative_int value with
                      | Some amount -> Some amount
                      | None -> fail "quantita" "Quantità intera non negativa non valida"; None
                in
                let prezzo =
                  match get "prezzo" with
                  | None -> fail "prezzo" "Campo mancante"; None
                  | Some value ->
                      match parse_price value with
                      | Some price -> Some price
                      | None -> fail "prezzo" "Prezzo non valido: usare cifre, virgola e due decimali"; None
                in
                let plants =
                  match codice, denominazione, quantita, prezzo with
                  | Some codice, Some denominazione, Some quantita, Some prezzo ->
                      { codice; denominazione; quantita; prezzo } :: plants
                  | _ -> plants
                in
                (plants, List.rev_append !row_errors errors)
              in
              let numbered = List.mapi (fun i row -> (i + 2, row)) records in
              let plants, errors = List.fold_left process ([], []) numbered in
              Ok { piante = List.rev plants; errori = List.rev errors }

let quote_field value =
  let needs_quotes = ref false in
  String.iter (function ';' | '"' | '\r' | '\n' -> needs_quotes := true | _ -> ()) value;
  if not !needs_quotes then value
  else begin
    let b = Buffer.create (String.length value + 2) in
    Buffer.add_char b '"';
    String.iter (fun c -> if c = '"' then Buffer.add_string b "\"\"" else Buffer.add_char b c) value;
    Buffer.add_char b '"';
    Buffer.contents b
  end

let export_csv plants =
  let b = Buffer.create 128 in
  Buffer.add_string b "codice;denominazione;quantita;prezzo\n";
  List.iter (fun plant ->
    if plant.quantita < 0 then invalid_arg "export_csv: quantità negativa";
    let price = match plant.prezzo with
      | None -> ""
      | Some cents ->
          if cents < 0 then invalid_arg "export_csv: prezzo negativo";
          Printf.sprintf "%d,%02d" (cents / 100) (cents mod 100)
    in
    let fields = [plant.codice; plant.denominazione; string_of_int plant.quantita; price] in
    Buffer.add_string b (String.concat ";" (List.map quote_field fields));
    Buffer.add_char b '\n'
  ) plants;
  Buffer.contents b

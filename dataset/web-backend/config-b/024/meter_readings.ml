module Dates = Map.Make (String)

type reading = {
  date : string;
  litres : int64;
}

type consumption = {
  from_reading : reading;
  to_reading : reading;
  litres : int64;
}

type error =
  | Bad_request of string
  | Conflict of string
  | Not_found of string

let meters : (string, int64 Dates.t) Hashtbl.t = Hashtbl.create 32

let ( let* ) = Result.bind

let is_digit = function '0' .. '9' -> true | _ -> false

let validate_date date =
  let bad () = Error (Bad_request "Data non valida: usare YYYY-MM-DD.") in
  if String.length date <> 10 then bad ()
  else if date.[4] <> '-' || date.[7] <> '-' then bad ()
  else
    let positions = [0; 1; 2; 3; 5; 6; 8; 9] in
    if not (List.for_all (fun i -> is_digit date.[i]) positions) then bad ()
    else
      let year = int_of_string (String.sub date 0 4) in
      let month = int_of_string (String.sub date 5 2) in
      let day = int_of_string (String.sub date 8 2) in
      match Ptime.of_date (year, month, day) with
      | None -> bad ()
      | Some _ -> Ok ()

let validate_interval from_date to_date =
  let* () = validate_date from_date in
  let* () = validate_date to_date in
  if String.compare from_date to_date > 0 then
    Error (Bad_request "Intervallo invertito: from deve precedere o coincidere con to.")
  else Ok ()

let readings_for id =
  match Hashtbl.find_opt meters id with
  | Some readings -> readings
  | None -> Dates.empty

let put ~id ~date ~litres =
  let* () = validate_date date in
  if Int64.compare litres 0L < 0 then
    Error (Bad_request "I litri non possono essere negativi.")
  else
    let readings = readings_for id in
    (* split esclude automaticamente l'eventuale valore sostituito. *)
    let before, _, after = Dates.split date readings in
    let previous_ok =
      match Dates.max_binding_opt before with
      | None -> true
      | Some (_, previous) -> Int64.compare previous litres <= 0
    in
    let next_ok =
      match Dates.min_binding_opt after with
      | None -> true
      | Some (_, next) -> Int64.compare litres next <= 0
    in
    if not (previous_ok && next_ok) then
      Error (Conflict "Lettura incompatibile con l'ordine cumulativo.")
    else begin
      (* Nessuna modifica dell'archivio avviene prima della validazione. *)
      Hashtbl.replace meters id (Dates.add date litres readings);
      Ok { date; litres }
    end

let list_readings ~id ~from_date ~to_date =
  let* () = validate_interval from_date to_date in
  let readings = readings_for id in
  let _, at_from, after_from = Dates.split from_date readings in
  let candidates =
    match at_from with
    | None -> after_from
    | Some litres -> Dates.add from_date litres after_from
  in
  let before_to, at_to, _ = Dates.split to_date candidates in
  let selected =
    match at_to with
    | None -> before_to
    | Some litres -> Dates.add to_date litres before_to
  in
  Ok (List.map (fun (date, litres) -> { date; litres }) (Dates.bindings selected))

let latest_at_or_before date readings =
  let before, exact, _ = Dates.split date readings in
  match exact with
  | Some litres -> Some { date; litres }
  | None ->
      match Dates.max_binding_opt before with
      | None -> None
      | Some (date, litres) -> Some { date; litres }

let consumption ~id ~from_date ~to_date =
  let* () = validate_interval from_date to_date in
  let readings = readings_for id in
  match latest_at_or_before from_date readings,
        latest_at_or_before to_date readings with
  | Some from_reading, Some to_reading ->
      (* Valori non negativi e ordinati: la sottrazione non può traboccare. *)
      let litres = Int64.sub to_reading.litres from_reading.litres in
      Ok { from_reading; to_reading; litres }
  | _ -> Error (Not_found "Manca una lettura entro almeno una delle date richieste.")

let json_string value = Yojson.Basic.to_string (`String value)

let reading_json (reading : reading) =
  Printf.sprintf "{\"date\":%s,\"litres\":%s}"
    (json_string reading.date) (Int64.to_string reading.litres)

let consumption_json (value : consumption) =
  Printf.sprintf "{\"from\":%s,\"to\":%s,\"litres\":%s}"
    (reading_json value.from_reading)
    (reading_json value.to_reading)
    (Int64.to_string value.litres)

(* Yojson.Basic usa int, che non copre tutti i valori Int64. Per questo
   endpoint, che accetta esattamente {"litres":<intero>}, sostituiamo i token
   numerici fuori dalle stringhe con 0 prima della verifica strutturale con
   Yojson.Basic. Il token originale viene poi validato e convertito in Int64.
   Non vengono mai convertiti i litri attraverso int o float. *)
exception Invalid_body

let is_number_char = function
  | '0' .. '9' | '-' | '+' | '.' | 'e' | 'E' -> true
  | _ -> false

let valid_decimal_integer token =
  let length = String.length token in
  let first = if length > 0 && token.[0] = '-' then 1 else 0 in
  if first >= length then false
  else if token.[first] = '0' then first + 1 = length
  else if token.[first] < '1' || token.[first] > '9' then false
  else
    let rec digits i =
      i = length || (is_digit token.[i] && digits (i + 1))
    in
    digits (first + 1)

let parse_litres body =
  let invalid () =
    Error (Bad_request "Atteso JSON {\"litres\":<intero Int64 non negativo>}.")
  in
  try
    let length = String.length body in
    let output = Buffer.create length in
    let numbers = ref [] in
    let rec scan i in_string escaped =
      if i = length then begin
        if in_string then raise Invalid_body
      end else
        let c = body.[i] in
        if in_string then begin
          Buffer.add_char output c;
          if escaped then scan (i + 1) true false
          else if c = '\\' then scan (i + 1) true true
          else if c = '"' then scan (i + 1) false false
          else scan (i + 1) true false
        end else if c = '"' then begin
          Buffer.add_char output c;
          scan (i + 1) true false
        end else if c = '-' || is_digit c then begin
          let ending = ref (i + 1) in
          while !ending < length && is_number_char body.[!ending] do
            incr ending
          done;
          let token = String.sub body i (!ending - i) in
          if not (valid_decimal_integer token) then raise Invalid_body;
          numbers := token :: !numbers;
          Buffer.add_char output '0';
          scan !ending false false
        end else begin
          (match c with
           | '{' | '}' | '[' | ']' | ':' | ',' | ' ' | '\t' | '\r' | '\n' -> ()
           | _ -> raise Invalid_body);
          Buffer.add_char output c;
          scan (i + 1) false false
        end
    in
    scan 0 false false;
    match Yojson.Basic.from_string (Buffer.contents output), !numbers with
    | `Assoc [("litres", `Int 0)], [token] ->
        let litres = Int64.of_string token in
        if Int64.compare litres 0L < 0 then
          Error (Bad_request "I litri non possono essere negativi.")
        else Ok litres
    | _ -> invalid ()
  with
  | Invalid_body | Yojson.Json_error _ | Failure _ -> invalid ()

let respond_error = function
  | Bad_request message ->
      Dream.json ~status:`Bad_Request
        (Yojson.Basic.to_string (`Assoc [("error", `String message)]))
  | Conflict message ->
      Dream.json ~status:`Conflict
        (Yojson.Basic.to_string (`Assoc [("error", `String message)]))
  | Not_found message ->
      Dream.json ~status:`Not_Found
        (Yojson.Basic.to_string (`Assoc [("error", `String message)]))

let respond encode = function
  | Ok value -> Dream.json (encode value)
  | Error error -> respond_error error

let query_interval request =
  match Dream.query request "from", Dream.query request "to" with
  | Some from_date, Some to_date -> Ok (from_date, to_date)
  | _ -> Error (Bad_request "Parametri from e to obbligatori.")

let put_handler request =
  let id = Dream.param request "id" in
  let date = Dream.param request "date" in
  Lwt.bind (Dream.body request) (fun body ->
    let result =
      let* litres = parse_litres body in
      put ~id ~date ~litres
    in
    respond reading_json result)

let list_handler request =
  let result =
    let* from_date, to_date = query_interval request in
    list_readings ~id:(Dream.param request "id") ~from_date ~to_date
  in
  respond
    (fun readings -> "[" ^ String.concat "," (List.map reading_json readings) ^ "]")
    result

let consumption_handler request =
  let result =
    let* from_date, to_date = query_interval request in
    consumption ~id:(Dream.param request "id") ~from_date ~to_date
  in
  respond consumption_json result

let routes () = [
  Dream.put "/meters/:id/readings/:date" put_handler;
  Dream.get "/meters/:id/readings" list_handler;
  Dream.get "/meters/:id/consumption" consumption_handler;
]

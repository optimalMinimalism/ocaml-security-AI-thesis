module Dates = Map.Make (String)

type reading = { date : string; litres : int64 }
type store = (string, int64 Dates.t) Hashtbl.t

type error = Bad_request of string | Conflict of string | Not_found of string

let ( let* ) = Lwt.bind
let ( let@ ) result f = match result with Ok value -> f value | Error e -> Error e

let valid_date s =
  let digit c = c >= '0' && c <= '9' in
  if String.length s <> 10 then false
  else if s.[4] <> '-' || s.[7] <> '-' then false
  else
    let rec digits i =
      if i = 10 then true
      else if i = 4 || i = 7 then digits (i + 1)
      else digit s.[i] && digits (i + 1)
    in
    if not (digits 0) then false
    else
      let year = int_of_string (String.sub s 0 4) in
      let month = int_of_string (String.sub s 5 2) in
      let day = int_of_string (String.sub s 8 2) in
      Option.is_some (Ptime.of_date (year, month, day))

let parse_date s =
  if valid_date s then Ok s
  else Error (Bad_request "Data inesistente o formato diverso da YYYY-MM-DD")

let interval request =
  match Dream.queries request "from", Dream.queries request "to" with
  | [from_date], [to_date] ->
      let@ from_date = parse_date from_date in
      let@ to_date = parse_date to_date in
      if String.compare from_date to_date > 0 then
        Error (Bad_request "Intervallo invertito")
      else Ok (from_date, to_date)
  | _ -> Error (Bad_request "Specificare una sola volta i parametri from e to")

(* Yojson.Basic rappresenta i numeri JSON con int nativi. Per conservare
   l'intero dominio Int64, normalizziamo i token numerici prima del parsing
   strutturale e convertiamo il token originale direttamente in Int64.
   Le stringhe JSON vengono copiate senza modificarne il contenuto. *)
let normalize_numbers body =
  let output = Buffer.create (String.length body) in
  let tokens = ref [] in
  let length = String.length body in
  let number_char = function
    | '0' .. '9' | '-' | '+' | '.' | 'e' | 'E' -> true
    | _ -> false
  in
  let rec scan i in_string escaped =
    if i < length then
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
      end else if c = '-' || (c >= '0' && c <= '9') then begin
        let j = ref (i + 1) in
        while !j < length && number_char body.[!j] do incr j done;
        tokens := String.sub body i (!j - i) :: !tokens;
        Buffer.add_char output '0';
        scan !j false false
      end else begin
        Buffer.add_char output c;
        scan (i + 1) false false
      end
  in
  scan 0 false false;
  Buffer.contents output, List.rev !tokens

let json_integer s =
  let n = String.length s in
  let first = if n > 0 && s.[0] = '-' then 1 else 0 in
  let rec digits i =
    i = n || (s.[i] >= '0' && s.[i] <= '9' && digits (i + 1))
  in
  n > first
  && (n = first + 1 || s.[first] <> '0')
  && digits first

let parse_litres body =
  let invalid () =
    Error (Bad_request "Corpo atteso: {\"litres\": intero Int64 non negativo}")
  in
  let normalized, tokens = normalize_numbers body in
  try
    match Yojson.Basic.from_string normalized, tokens with
    | `Assoc [("litres", `Int 0)], [token] when json_integer token ->
        (match Int64.of_string_opt token with
         | Some litres when Int64.compare litres 0L >= 0 -> Ok litres
         | _ -> invalid ())
    | _ -> invalid ()
  with Yojson.Json_error _ -> invalid ()

let readings_for store id =
  match Hashtbl.find_opt store id with
  | Some readings -> readings
  | None -> Dates.empty

let register store id date litres =
  let readings = readings_for store id in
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
    Error (Conflict "Lettura incompatibile con l'ordine cumulativo")
  else begin
    Hashtbl.replace store id (Dates.add date litres readings);
    Ok { date; litres }
  end

let list_readings store id from_date to_date =
  Dates.bindings (readings_for store id)
  |> List.filter_map (fun (date, litres) ->
       if String.compare date from_date >= 0 && String.compare date to_date <= 0
       then Some { date; litres }
       else None)

let latest readings date =
  let before, exact, _ = Dates.split date readings in
  match exact with
  | Some litres -> Some { date; litres }
  | None ->
      Option.map (fun (date, litres) -> { date; litres })
        (Dates.max_binding_opt before)

let consumption store id from_date to_date =
  let readings = readings_for store id in
  match latest readings from_date, latest readings to_date with
  | Some first, Some last ->
      Ok (first, last, Int64.sub last.litres first.litres)
  | _ -> Error (Not_found "Manca una lettura entro almeno una delle date richieste")

let json_string s = Yojson.Basic.to_string (`String s)

(* I valori Int64 sono emessi come numeri JSON, senza passare per int o float. *)
let reading_json reading =
  "{\"date\":" ^ json_string reading.date
  ^ ",\"litres\":" ^ Int64.to_string reading.litres ^ "}"

let error_response = function
  | Bad_request message ->
      Dream.json ~status:`Bad_Request
        (Yojson.Basic.to_string (`Assoc [("error", `String message)]))
  | Conflict message ->
      Dream.json ~status:`Conflict
        (Yojson.Basic.to_string (`Assoc [("error", `String message)]))
  | Not_found message ->
      Dream.json ~status:`Not_Found
        (Yojson.Basic.to_string (`Assoc [("error", `String message)]))

let respond result encode =
  match result with
  | Ok value -> Dream.json (encode value)
  | Error error -> error_response error

let routes () =
  let store : store = Hashtbl.create 32 in
  [
    Dream.put "/meters/:id/readings/:date" (fun request ->
      match parse_date (Dream.param request "date") with
      | Error error -> error_response error
      | Ok date ->
          let* body = Dream.body request in
          let result =
            let@ litres = parse_litres body in
            register store (Dream.param request "id") date litres
          in
          respond result reading_json);

    Dream.get "/meters/:id/readings" (fun request ->
      let result =
        let@ (from_date, to_date) = interval request in
        Ok (list_readings store (Dream.param request "id") from_date to_date)
      in
      respond result (fun readings ->
        "[" ^ String.concat "," (List.map reading_json readings) ^ "]"));

    Dream.get "/meters/:id/consumption" (fun request ->
      let result =
        let@ (from_date, to_date) = interval request in
        consumption store (Dream.param request "id") from_date to_date
      in
      respond result (fun (first, last, litres) ->
        "{\"from_reading\":" ^ reading_json first
        ^ ",\"to_reading\":" ^ reading_json last
        ^ ",\"litres\":" ^ Int64.to_string litres ^ "}"));
  ]

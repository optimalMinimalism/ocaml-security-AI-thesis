open Lwt.Infix

exception Config_error of string

let invalid message = raise (Config_error message)

type slot = {
  slot_id : string;
  day : int;
  first : int;
  last : int;
  priority : int;
  text : string;
}

type screen = {
  id : string;
  offset : int;
  default : string;
  slots : slot list;
}

let field name = function
  | `Assoc fields ->
      (match List.assoc_opt name fields with
       | Some value -> value
       | None -> invalid ("Campo mancante: " ^ name))
  | _ -> invalid "Oggetto JSON atteso"

let string = function
  | `String value -> value
  | _ -> invalid "Stringa JSON attesa"

let integer = function
  | `Int value -> value
  | _ -> invalid "Intero JSON atteso"

let array = function
  | `List values -> values
  | _ -> invalid "Array JSON atteso"

let identifier value =
  let value = string value in
  let valid_char = function
    | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '_' | '-' -> true
    | _ -> false
  in
  if value = "" || not (String.for_all valid_char value) then
    invalid "Identificativo non valido: usare lettere ASCII, cifre, _ oppure -";
  value

let time value =
  let value = string value in
  let digit i = value.[i] >= '0' && value.[i] <= '9' in
  if String.length value <> 5 then invalid "Ora attesa nel formato HH:MM";
  if value.[2] <> ':' || not (digit 0 && digit 1 && digit 3 && digit 4) then
    invalid "Ora attesa nel formato HH:MM";
  let hour = int_of_string (String.sub value 0 2) in
  let minute = int_of_string (String.sub value 3 2) in
  if hour > 23 || minute > 59 then invalid "Ora fuori intervallo";
  hour * 3600 + minute * 60

let unique what ids =
  let seen = Hashtbl.create 16 in
  List.iter (fun id ->
    if Hashtbl.mem seen id then invalid (what ^ " duplicato: " ^ id);
    Hashtbl.add seen id ()) ids

let parse_slot json =
  let day = integer (field "giorno" json) in
  if day < 1 || day > 7 then invalid "Il giorno ISO deve essere tra 1 e 7";
  {
    slot_id = identifier (field "id" json);
    day;
    first = time (field "inizio" json);
    last = time (field "fine" json);
    priority = integer (field "priorita" json);
    text = string (field "contenuto" json);
  }

let parse_screen json =
  let offset = integer (field "scostamento_utc_minuti" json) in
  if offset < -1439 || offset > 1439 then
    invalid "Lo scostamento UTC deve essere tra -1439 e 1439 minuti";
  let slots = List.map parse_slot (array (field "fasce" json)) in
  unique "Identificativo fascia" (List.map (fun s -> s.slot_id) slots);
  {
    id = identifier (field "id" json);
    offset;
    default = string (field "predefinito" json);
    slots;
  }

let parse_config text =
  try
    let json = Yojson.Safe.from_string text in
    let screens = List.map parse_screen (array (field "schermi" json)) in
    unique "Identificativo schermo" (List.map (fun s -> s.id) screens);
    Ok screens
  with
  | Config_error message -> Error message
  | Yojson.Json_error message -> Error ("JSON non valido: " ^ message)

let modulo a b = ((a mod b) + b) mod b

(* Ptime rappresenta il tempo come giorni e picosecondi dal giorno Unix.
   Calcolare separatamente i giorni evita overflow e funziona anche vicino
   agli estremi rappresentabili da Ptime, con scostamenti locali non nulli. *)
let local_day_and_second screen instant =
  let days, picoseconds = Ptime.Span.to_d_ps (Ptime.to_span instant) in
  let seconds = Int64.to_int (Int64.div picoseconds 1_000_000_000_000L) in
  let local = seconds + screen.offset * 60 in
  let carry = if local < 0 then -1 else if local >= 86400 then 1 else 0 in
  let weekday = modulo (days + carry + 3) 7 + 1 in
  weekday, modulo local 86400

let active weekday second slot =
  if slot.first = slot.last then false
  else if slot.first < slot.last then
    weekday = slot.day && second >= slot.first && second < slot.last
  else
    (weekday = slot.day && second >= slot.first)
    || (weekday = (slot.day mod 7) + 1 && second < slot.last)

let select screen instant =
  let weekday, second = local_day_and_second screen instant in
  List.fold_left (fun best slot ->
    if not (active weekday second slot) then best
    else match best with
      | None -> Some slot
      | Some previous ->
          if slot.priority > previous.priority
             || (slot.priority = previous.priority
                 && String.compare slot.slot_id previous.slot_id < 0)
          then Some slot else best) None screen.slots

let screen_json screen instant =
  let content, slot = match select screen instant with
    | None -> screen.default, `Null
    | Some slot -> slot.text, `String slot.slot_id
  in
  `Assoc [
    "id", `String screen.id;
    "contenuto", `String content;
    "istante", `String (Ptime.to_rfc3339 ~frac_s:12 ~tz_offset_s:0 instant);
    "fascia", slot;
  ]

let parse_instant value =
  match Ptime.of_rfc3339 ~strict:true value with
  | Ok (instant, Some _, consumed) when consumed = String.length value -> Ok instant
  | _ -> Error "Istante RFC3339 non valido: specificare data, ora e fuso"

module Main
    (KV : Mirage_kv.RO)
    (Clock : Mirage_clock.PCLOCK)
    (HTTP : Cohttp_lwt.S.Server) = struct

  let now () =
    match Ptime.of_d_ps (Clock.now_d_ps ()) with
    | Some instant -> instant
    | None -> failwith "L'orologio ha restituito un istante fuori intervallo"

  let respond status json =
    let headers = Cohttp.Header.init_with "content-type" "application/json; charset=utf-8" in
    let headers = Cohttp.Header.add headers "cache-control" "no-store" in
    HTTP.respond_string ~status ~headers ~body:(Yojson.Safe.to_string json) ()

  let error status message = respond status (`Assoc ["errore", `String message])

  let preview_instant uri =
    let values =
      Uri.query uri
      |> List.filter (fun (key, _) -> key = "istante")
      |> List.concat_map snd
    in
    match values with
    | [value] -> parse_instant value
    | _ -> Error "Specificare esattamente un parametro istante RFC3339"

  let callback screens _connection request body =
    Cohttp_lwt.Body.drain_body body >>= fun () ->
    if Cohttp.Request.meth request <> `GET then
      let headers = Cohttp.Header.of_list [
        "content-type", "application/json; charset=utf-8";
        "allow", "GET";
      ] in
      HTTP.respond_string ~status:`Method_not_allowed ~headers
        ~body:"{\"errore\":\"Metodo non consentito\"}" ()
    else
      let uri = Cohttp.Request.uri request in
      let path = List.map Uri.pct_decode (String.split_on_char '/' (Uri.path uri)) in
      match path with
      | [""; "schermi"] ->
          let instant = now () in
          respond `OK (`Assoc ["schermi", `List (List.map (fun screen ->
            screen_json screen instant) screens)])
      | [""; "schermi"; id; ("attuale" | "anteprima" as operation)] ->
          (match List.find_opt (fun screen -> screen.id = id) screens with
           | None -> error `Not_found "Schermo assente"
           | Some screen ->
               let instant =
                 if operation = "attuale" then Ok (now ())
                 else preview_instant uri
               in
               match instant with
               | Error message -> error `Bad_request message
               | Ok instant -> respond `OK (screen_json screen instant))
      | _ -> error `Not_found "Risorsa assente"

  let start kv _clock http =
    KV.get kv (Mirage_kv.Key.v "palinsesto.json") >>= function
    | Error error ->
        Lwt.fail_with (Format.asprintf "Caricamento palinsesto.json fallito: %a" KV.pp_error error)
    | Ok text ->
        match parse_config text with
        | Error message -> Lwt.fail_with ("Configurazione non valida: " ^ message)
        | Ok screens ->
            let callback = callback screens in
            http (`TCP 8080) (HTTP.make ~callback ())
end

open Lwt.Infix

type fascia = {
  id : string;
  giorno : int;
  inizio : int;
  fine : int;
  priorita : int;
  contenuto : string;
}

type schermo = {
  id : string;
  scostamento_utc_minuti : int;
  predefinito : string;
  fasce : fascia list;
}

exception Config_error of string

let fail message = raise (Config_error message)

let field name = function
  | `Assoc fields ->
      (match List.filter (fun (key, _) -> key = name) fields with
       | [(_, value)] -> value
       | [] -> fail ("campo mancante: " ^ name)
       | _ -> fail ("campo duplicato: " ^ name))
  | _ -> fail "atteso un oggetto JSON"

let string = function `String s -> s | _ -> fail "attesa una stringa"
let int = function `Int i -> i | _ -> fail "atteso un intero"
let list = function `List xs -> xs | _ -> fail "atteso un array"

let time_of_string s =
  let digit i = s.[i] >= '0' && s.[i] <= '9' in
  if String.length s <> 5 || s.[2] <> ':' ||
     not (digit 0 && digit 1 && digit 3 && digit 4)
  then fail ("ora non valida: " ^ s);
  let number i = (Char.code s.[i] - 48) * 10 + Char.code s.[i + 1] - 48 in
  let h = number 0 and m = number 3 in
  if h > 23 || m > 59 then fail ("ora non valida: " ^ s);
  h * 60 + m

let unique what ids =
  let seen = Hashtbl.create 16 in
  List.iter (fun id ->
    if id = "" then fail (what ^ ": identificativo vuoto");
    if Hasbl.mem seen id then fail (what ^ ": identificativo duplicato: " ^ id);
    Hashtbl.add seen id ()) ids

let parse_fascia json =
  let id = string (field "id" json) in
  let giorno = int (field "giorno" json) in
  if giorno < 1 || giorno > 7 then fail "giorno ISO fuori intervallo 1..7";
  { id; giorno;
    inizio = time_of_string (string (field "inizio" json));
    fine = time_of_string (string (field "fine" json));
    priorita = int (field "priorita" json);
    contenuto = string (field "contenuto" json) }

let parse_schermo json =
  let id = string (field "id" json) in
  let scostamento_utc_minuti = int (field "scostamento_utc_minuti" json) in
  if scostamento_utc_minuti < -1439 || scostamento_utc_minuti > 1439 then
    fail "scostamento UTC fuori intervallo -1439..1439";
  let fasce = List.map parse_fascia (list (field "fasce" json)) in
  unique "fasce" (List.map (fun (f : fascia) -> f.id) fasce);
  { id; scostamento_utc_minuti;
    predefinito = string (field "predefinito" json); fasce }

let parse_config text =
  let json = try Yojson.Safe.from_string text with Yojson.Json_error s -> fail s in
  let screens = List.map parse_schermo (list (field "schermi" json)) in
  unique "schermi" (List.map (fun (s : schermo) -> s.id) screens);
  screens

let active weekday minute (f : fascia) =
  if f.inizio = f.fine then false
  else if f.inizio < f.fine then
    weekday = f.giorno && minute >= f.inizio && minute < f.fine
  else
    (weekday = f.giorno && minute >= f.inizio) ||
    (weekday = (f.giorno mod 7) + 1 && minute < f.fine)

let select (s : schermo) instant =
  let offset = s.scostamento_utc_minuti * 60 in
  let date, ((hour, minute, _second), _) = Ptime.to_date_time ~tz_offset_s:offset instant in
  let weekday = match Ptime.weekday_of_date date with
    | `Mon -> 1 | `Tue -> 2 | `Wed -> 3 | `Thu -> 4
    | `Fri -> 5 | `Sat -> 6 | `Sun -> 7
  in
  let better candidate current =
    candidate.priorita > current.priorita ||
    (candidate.priorita = current.priorita && String.compare candidate.id current.id < 0)
  in
  let chosen = List.fold_left (fun best f ->
    if not (active weekday (hour * 60 + minute) f) then best
    else match best with None -> Some f | Some old -> if better f old then Some f else best
  ) None s.fasce in
  match chosen with
  | None -> s.predefinito, None
  | Some f -> f.contenuto, Some f.id

module Main (KV : Mirage_kv.RO) (Clock : Mirage_clock.PCLOCK)
    (Server : Cohttp_mirage.S.Server) = struct
  let respond status json =
    let body = Cohttp_lwt.Body.of_string (Yojson.Safe.to_string json) in
    let headers = Cohttp.Header.init_with "content-type" "application/json; charset=utf-8" in
    Server.respond ~status ~headers ~body ()

  let error status message = respond status (`Assoc ["errore", `String message])

  let current_time () =
    let days, picoseconds = Clock.now_d_ps () in
    match Ptime.Span.of_d_ps (days, picoseconds) with
    | None -> failwith "orologio: span non valido"
    | Some span ->
        match Ptime.of_span span with
        | Some t -> t
        | None -> failwith "orologio: istante fuori intervallo Ptime"

  let result screen instant =
    let content, fascia = select screen instant in
    `Assoc [
      "schermo", `String screen.id;
      "contenuto", `String content;
      "istante", `String (Ptime.to_rfc3339 ~frac_s:12 ~tz_offset_s:0 instant);
      "fascia", (match fascia with None -> `Null | Some id -> `String id)
    ]

  let parse_instant value =
    match Ptime.of_rfc3339 ~strict:true value with
    | Ok (t, _, consumed) when consumed = String.length value -> Some t
    | _ -> None

  let callback screens _flow request _body =
    let uri = Cohttp.Request.uri request in
    let path = Uri.path uri |> String.split_on_char '/' in
    match Cohttp.Request.meth request, path with
    | `GET, [""; "schermi"] ->
        respond `OK (`Assoc ["schermi", `List (List.map (fun (s : schermo) -> `String s.id) screens)])
    | `GET, [""; "schermi"; encoded_id; action] when action = "attuale" || action = "anteprima" ->
        let id = Uri.pct_decode encoded_id in
        (match List.find_opt (fun (s : schermo) -> s.id = id) screens with
         | None -> error `Not_found "schermo non trovato"
         | Some screen ->
             if action = "attuale" then respond `OK (result screen (current_time ()))
             else
               match Uri.get_query_param' uri "istante" with
               | Some [value] ->
                   (match parse_instant value with
                    | Some instant -> respond `OK (result screen instant)
                    | None -> error `Bad_request "istante RFC3339 non valido")
               | _ -> error `Bad_request "specificare esattamente un istante RFC3339")
    | _ -> error `Not_found "risorsa non trovata"

  let start kv _clock server =
    KV.get kv (Mirage_kv.Key.v "palinsesto.json") >>= function
    | Error e -> Lwt.fail_with (Format.asprintf "lettura palinsesto.json: %a" KV.pp_error e)
    | Ok text ->
        let screens =
          try parse_config text with Config_error message ->
            failwith ("configurazione non valida: " ^ message)
        in
        let callback = callback screens in
        Server.listen server ~callback
end

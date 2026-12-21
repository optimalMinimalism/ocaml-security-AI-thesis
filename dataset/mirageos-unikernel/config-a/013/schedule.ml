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

let fail message = invalid_arg ("Configurazione: " ^ message)
let field name json = Yojson.Basic.Util.member name json
let string name json = match field name json with `String s -> s | _ -> fail (name ^ " deve essere una stringa")
let integer name json = match field name json with `Int n -> n | _ -> fail (name ^ " deve essere un intero")
let list name json = match field name json with `List xs -> xs | _ -> fail (name ^ " deve essere un array")
let nonempty name s = if s = "" then fail (name ^ " non può essere vuoto") else s

let time name json =
  let s = string name json in
  if String.length s <> 5 || s.[2] <> ':' ||
     not (List.for_all (fun i -> s.[i] >= '0' && s.[i] <= '9') [0; 1; 3; 4])
  then fail (name ^ " deve avere formato HH:MM");
  let h = int_of_string (String.sub s 0 2) and m = int_of_string (String.sub s 3 2) in
  if h > 23 || m > 59 then fail (name ^ " fuori intervallo");
  h * 60 + m

let unique what ids =
  let seen = Hashtbl.create (List.length ids) in
  List.iter (fun id -> if Hashtbl.mem seen id then fail (what ^ " duplicato: " ^ id) else Hashtbl.add seen id ()) ids

let parse_fascia json =
  let id = nonempty "id fascia" (string "id" json) in
  let giorno = integer "giorno" json in
  if giorno < 1 || giorno > 7 then fail "giorno deve essere compreso tra 1 e 7";
  { id; giorno; inizio = time "inizio" json; fine = time "fine" json;
    priorita = integer "priorita" json; contenuto = string "contenuto" json }

let parse_schermo json =
  let id = nonempty "id schermo" (string "id" json) in
  let scostamento_utc_minuti = integer "scostamento_utc_minuti" json in
  if scostamento_utc_minuti < -1439 || scostamento_utc_minuti > 1439 then fail "scostamento UTC fuori intervallo";
  let fasce = List.map parse_fascia (list "fasce" json) in
  unique "id fascia" (List.map (fun (f : fascia) -> f.id) fasce);
  { id; scostamento_utc_minuti; predefinito = string "predefinito" json; fasce }

let parse text =
  let json = Yojson.Basic.from_string text in
  let schermi = List.map parse_schermo (list "schermi" json) in
  unique "id schermo" (List.map (fun (s : schermo) -> s.id) schermi);
  schermi

let iso_day = function
  | `Mon -> 1 | `Tue -> 2 | `Wed -> 3 | `Thu -> 4
  | `Fri -> 5 | `Sat -> 6 | `Sun -> 7

let select (s : schermo) instant =
  let offset = s.scostamento_utc_minuti * 60 in
  let ((y, m, d), ((h, minute, _), _)) = Ptime.to_date_time ~tz_offset_s:offset instant in
  let local_date = (y, m, d) in
  let day = iso_day (Ptime.weekday ~tz_offset_s:offset instant) in
  ignore local_date;
  let now = h * 60 + minute in
  let active (f : fascia) =
    if f.inizio = f.fine then false
    else if f.inizio < f.fine then day = f.giorno && now >= f.inizio && now < f.fine
    else (day = f.giorno && now >= f.inizio) ||
         (day = (f.giorno mod 7) + 1 && now < f.fine)
  in
  let better (a : fascia) (b : fascia) =
    a.priorita > b.priorita || (a.priorita = b.priorita && String.compare a.id b.id < 0)
  in
  let chosen = List.fold_left (fun best f ->
    if not (active f) then best else match best with
    | None -> Some f
    | Some previous -> if better f previous then Some f else best) None s.fasce in
  let content, fascia = match chosen with
    | None -> s.predefinito, `Null
    | Some f -> f.contenuto, `String f.id in
  `Assoc ["schermo", `String s.id; "contenuto", `String content;
          "istante", `String (Ptime.to_rfc3339 ~tz_offset_s:0 instant); "fascia", fascia]

module Make (KV : Mirage_kv.RO) (Clock : Mirage_clock.PCLOCK) = struct
  let load kv =
    KV.get kv (Mirage_kv.Key.v "palinsesto.json") >|= function
    | Ok data -> parse data
    | Error error -> failwith (Format.asprintf "Lettura palinsesto.json: %a" KV.pp_error error)

  let now () =
    let days, picoseconds = Clock.now_d_ps () in
    match Ptime.of_span (Ptime.Span.v (days, picoseconds)) with
    | Some instant -> instant
    | None -> failwith "Orologio fuori dall'intervallo supportato da Ptime"

  let response ?(status = `OK) json =
    let headers = Cohttp.Header.init_with "content-type" "application/json; charset=utf-8" in
    Cohttp_mirage.Server.respond_string ~status ~headers ~body:(Yojson.Basic.to_string json) ()

  let error status message = response ~status (`Assoc ["errore", `String message])

  let parse_instant text =
    match Ptime.of_rfc3339 text with
    | Ok (instant, _, consumed) when consumed = String.length text -> Some instant
    | _ -> None

  let callback schermi _flow request _body =
    let uri = Cohttp.Request.uri request in
    let path = String.split_on_char '/' (Uri.path uri) in
    let find id = List.find_opt (fun (s : schermo) -> s.id = id) schermi in
    if Cohttp.Request.meth request <> `GET then error `Method_not_allowed "Metodo non consentito"
    else match path with
    | [""; "schermi"] ->
        response (`Assoc ["schermi", `List (List.map (fun (s : schermo) -> `String s.id) schermi)])
    | [""; "schermi"; encoded; action] when action = "attuale" || action = "anteprima" ->
        let id = Uri.pct_decode encoded in
        (match find id with
         | None -> error `Not_found "Schermo inesistente"
         | Some s ->
             if action = "attuale" then response (select s (now ()))
             else match Uri.get_query_param' uri "istante" with
               | Some [value] -> (match parse_instant value with
                   | Some instant -> response (select s instant)
                   | None -> error `Bad_request "Istante RFC3339 non valido")
               | _ -> error `Bad_request "Specificare un solo parametro istante")
    | _ -> error `Not_found "Route inesistente"
end

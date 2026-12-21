open Js_of_ocaml

type minute = int
type room = {
  room_id : string;
  name : string;
  theme : string;
  recommended_duration : int;
  opens_at : minute;
  closes_at : minute;
}
type guided_session = {
  session_id : string;
  title : string;
  session_theme : string;
  room_id : string;
  starts_at : minute;
  duration : int;
}
type catalog = { rooms : room list; sessions : guided_session list }
type position = Entrance | At_room of string
type transfer = { origin : position; destination : position; minutes : int }
type step = Room of string | Session of string
type mode = Planning | Visiting
type incompatibility = Outside_opening | Missed_session | After_exit
type scheduled_step = {
  step : step;
  room_id : string;
  arrival : minute;
  waiting : int;
  starts : minute;
  finishes : minute;
  issues : incompatibility list;
}
type outcome = Completed | Skipped
type history_entry = {
  planned : scheduled_step;
  outcome : outcome;
  actual_time : minute;
  position_after : position;
}
type config = {
  catalog : catalog;
  transfers : transfer list;
  entry_time : minute;
  exit_time : minute;
  initial_steps : step list;
}
type state = {
  mutable mode : mode;
  mutable queue : step list;
  mutable history : history_entry list;
  mutable position : position;
  mutable clock : minute;
  mutable entry : minute;
  mutable exit : minute;
  mutable theme_filter : string option;
  mutable actual_draft : string;
  mutable error : string option;
}

let room (c : catalog) id : room =
  List.find (fun (r : room) -> r.room_id = id) c.rooms

let session (c : catalog) id : guided_session =
  List.find (fun (s : guided_session) -> s.session_id = id) c.sessions

let destination c = function
  | Room id -> id
  | Session id -> (session c id).room_id

let title c = function
  | Room id -> (room c id).name
  | Session id -> (session c id).title

let time t = Printf.sprintf "%02d:%02d" (t / 60) (t mod 60)
let valid_time t = t >= 0 && t <= 1440
let check condition message =
  if not condition then invalid_arg ("Museum_visit: " ^ message)
let unique xs = List.length xs = List.length (List.sort_uniq compare xs)

let validate (cfg : config) =
  let c = cfg.catalog in
  check (valid_time cfg.entry_time && valid_time cfg.exit_time
         && cfg.entry_time <= cfg.exit_time) "intervallo di visita non valido";
  check (unique (List.map (fun (r : room) -> r.room_id) c.rooms))
    "identificativi sala duplicati";
  check (unique (List.map (fun (s : guided_session) -> s.session_id) c.sessions))
    "identificativi sessione duplicati";
  List.iter (fun (r : room) ->
    check (r.room_id <> "" && r.recommended_duration > 0
      && r.recommended_duration <= 1440
      && valid_time r.opens_at && valid_time r.closes_at
      && r.opens_at <= r.closes_at) "dati sala non validi") c.rooms;
  let known_room id = List.exists (fun (r : room) -> r.room_id = id) c.rooms in
  List.iter (fun (s : guided_session) ->
    check (s.session_id <> "" && known_room s.room_id
      && valid_time s.starts_at && s.duration > 0 && s.duration <= 1440)
      "dati sessione non validi") c.sessions;
  let positions = Entrance :: List.map (fun (r : room) -> At_room r.room_id) c.rooms in
  List.iter (fun (t : transfer) ->
    check (List.mem t.origin positions && List.mem t.destination positions
      && t.minutes >= 0 && t.minutes <= 1440
      && (t.origin <> t.destination || t.minutes = 0))
      "trasferimento non valido") cfg.transfers;
  List.iter (fun origin -> List.iter (fun destination ->
    check (List.length (List.filter (fun (t : transfer) ->
      t.origin = origin && t.destination = destination) cfg.transfers) = 1)
      "matrice incompleta o coppia duplicata") positions) positions;
  check (unique cfg.initial_steps) "tappe iniziali duplicate";
  List.iter (function
    | Room id -> check (known_room id) "sala iniziale sconosciuta"
    | Session id -> check (List.exists (fun (s : guided_session) ->
        s.session_id = id) c.sessions) "sessione iniziale sconosciuta") cfg.initial_steps

let transfer cfg origin destination =
  (List.find (fun (t : transfer) ->
    t.origin = origin && t.destination = destination) cfg.transfers).minutes

let schedule cfg st =
  let rec loop position clock = function
    | [] -> []
    | step :: rest ->
        let room_id = destination cfg.catalog step in
        let r = room cfg.catalog room_id in
        let arrival = clock + transfer cfg position (At_room room_id) in
        let starts, duration, missed, nominal_outside = match step with
          | Room _ -> max arrival r.opens_at, r.recommended_duration, false, false
          | Session id ->
              let s = session cfg.catalog id in
              max arrival s.starts_at, s.duration, arrival > s.starts_at,
              (s.starts_at < r.opens_at || s.starts_at + s.duration > r.closes_at)
        in
        let finishes = starts + duration in
        let issues =
          (if nominal_outside || starts < r.opens_at || finishes > r.closes_at
           then [Outside_opening] else [])
          @ (if missed then [Missed_session] else [])
          @ (if finishes > st.exit then [After_exit] else [])
        in
        { step; room_id; arrival; waiting = starts - arrival;
          starts; finishes; issues }
        :: loop (At_room room_id) finishes rest
  in
  loop st.position st.clock st.queue

let issue_text = function
  | Outside_opening -> "Visita fuori dall'apertura della sala"
  | Missed_session -> "Arrivo successivo all'inizio fisso della sessione"
  | After_exit -> "Fine successiva all'uscita desiderata"

let mount root cfg =
  validate cfg;
  let st = {
    mode = Planning; queue = cfg.initial_steps; history = [];
    position = Entrance; clock = cfg.entry_time; entry = cfg.entry_time;
    exit = cfg.exit_time; theme_filter = None; actual_draft = ""; error = None;
  } in
  let doc = Dom_html.document in
  let append parent child = Dom.appendChild parent child in
  let element parent tag =
    let e = doc##createElement (Js.string tag) in
    append parent e; e
  in
  let text parent tag value =
    let e = element parent tag in
    append e (doc##createTextNode (Js.string value)); e
  in
  let paragraph parent value = ignore (text parent "p" value) in
  let heading parent level value = ignore (text parent level value) in
  let button parent label disabled action =
    let b = Dom_html.createButton doc in
    b##.type_ := Js.string "button";
    b##.disabled := Js.bool disabled;
    append b (doc##createTextNode (Js.string label));
    b##.onclick := Dom_html.handler (fun _ -> action (); Js._false);
    append parent b
  in
  let number parent label value disabled change =
    let wrapper = element parent "label" in
    append wrapper (doc##createTextNode (Js.string (label ^ " ")));
    let input = Dom_html.createInput doc in
    input##.type_ := Js.string "number";
    input##setAttribute (Js.string "min") (Js.string "0");
    input##setAttribute (Js.string "max") (Js.string "1440");
    input##setAttribute (Js.string "step") (Js.string "1");
    input##.value := Js.string value;
    input##.disabled := Js.bool disabled;
    input##.onchange := Dom_html.handler (fun _ ->
      change (Js.to_string input##.value); Js._false);
    append wrapper input;
    input
  in
  let parse raw =
    match int_of_string_opt (String.trim raw) with
    | Some n when valid_time n -> Some n
    | _ -> None
  in
  let position_name = function
    | Entrance -> "Ingresso"
    | At_room id -> (room cfg.catalog id).name
  in
  let occupied step = List.mem step st.queue ||
    List.exists (fun h -> h.planned.step = step) st.history
  in
  let rec render () =
    root##.innerHTML := Js.string "";
    let page = element root "div" in
    page##.className := Js.string "museum-visit";
    heading page "h1" "La tua visita al museo";
    paragraph page ("Modalità: " ^ (match st.mode with
      | Planning -> "pianificazione" | Visiting -> "visita"));
    (match st.error with
     | None -> ()
     | Some message ->
         let e = text page "p" message in
         e##.className := Js.string "error";
         e##setAttribute (Js.string "role") (Js.string "alert"));
    let times = element page "section" in
    heading times "h2" "Orari generali";
    ignore (number times "Ingresso (minuti)" (string_of_int st.entry)
      (st.mode = Visiting || st.history <> []) (fun raw ->
        if st.mode = Planning && st.history = [] then
          match parse raw with
          | Some n when n <= st.exit ->
              st.entry <- n; st.clock <- n; st.error <- None; render ()
          | _ -> fail "Ingresso non valido: deve precedere o coincidere con l'uscita."));
    ignore (number times "Uscita desiderata (minuti)" (string_of_int st.exit)
      (st.mode = Visiting) (fun raw ->
        if st.mode = Planning then
          match parse raw with
          | Some n when n >= st.clock -> st.exit <- n; st.error <- None; render ()
          | _ -> fail "Uscita non valida: deve essere almeno pari al tempo di partenza corrente."));
    paragraph times ("Punto di partenza della coda: " ^ position_name st.position
      ^ ", ore " ^ time st.clock ^ ". Uscita desiderata: " ^ time st.exit);
    if st.history <> [] then
      paragraph times "L'ingresso è bloccato: la coda riparte dall'ultimo avanzamento registrato.";
    let catalog = element page "section" in
    heading catalog "h2" "Catalogo";
    let themes = List.sort_uniq String.compare
      (List.map (fun (r : room) -> r.theme) cfg.catalog.rooms @
       List.map (fun (s : guided_session) -> s.session_theme) cfg.catalog.sessions) in
    paragraph catalog ("Filtro: " ^ Option.value st.theme_filter ~default:"Tutti i temi");
    button catalog "Tutti i temi" false (fun () -> st.theme_filter <- None; render ());
    List.iter (fun theme -> button catalog theme false
      (fun () -> st.theme_filter <- Some theme; render ())) themes;
    let visible theme = match st.theme_filter with None -> true | Some t -> t = theme in
    let add parent step =
      let used = occupied step in
      button parent (if used then "Già presente nella coda o nello storico" else "Aggiungi")
        (st.mode = Visiting || used)
        (fun () -> if st.mode = Planning && not (occupied step) then (
          st.queue <- st.queue @ [step]; st.error <- None; render ()))
    in
    heading catalog "h3" "Sale";
    List.iter (fun (r : room) -> if visible r.theme then (
      let item = element catalog "article" in
      heading item "h4" r.name;
      paragraph item (Printf.sprintf "%s · %d min · apertura %s–%s"
        r.theme r.recommended_duration (time r.opens_at) (time r.closes_at));
      add item (Room r.room_id))) cfg.catalog.rooms;
    heading catalog "h3" "Sessioni guidate";
    List.iter (fun (s : guided_session) -> if visible s.session_theme then (
      let item = element catalog "article" in
      let r = room cfg.catalog s.room_id in
      heading item "h4" s.title;
      paragraph item (Printf.sprintf "%s · %s · %d min · inizio fisso %s · fine %s · sala aperta %s–%s"
        s.session_theme r.name s.duration (time s.starts_at)
        (time (s.starts_at + s.duration)) (time r.opens_at) (time r.closes_at));
      add item (Session s.session_id))) cfg.catalog.sessions;
    let planned = schedule cfg st in
    let itinerary = element page "section" in
    heading itinerary "h2" (if st.mode = Visiting then "Percorso rimanente" else "Itinerario");
    if st.queue = [] then
      paragraph itinerary (if st.history = [] then "Nessuna tappa selezionata." else "Visita terminata.");
    let ordered = element itinerary "ol" in
    List.iteri (fun index p ->
      let item = element ordered "li" in
      heading item "h3" ((if st.mode = Visiting && index = 0 then "Tappa corrente: " else "")
        ^ title cfg.catalog p.step);
      paragraph item (Printf.sprintf "Sala: %s · Arrivo %s · Attesa %d min · Inizio %s · Fine %s"
        (room cfg.catalog p.room_id).name (time p.arrival) p.waiting
        (time p.starts) (time p.finishes));
      List.iter (fun issue ->
        let e = text item "p" (issue_text issue) in
        e##.className := Js.string "error") p.issues;
      button item "Su" (st.mode = Visiting || index = 0)
        (fun () -> move index (-1));
      button item "Giù" (st.mode = Visiting || index = List.length st.queue - 1)
        (fun () -> move index 1);
      button item "Rimuovi" (st.mode = Visiting) (fun () ->
        if st.mode = Planning then (
          st.queue <- List.filteri (fun i _ -> i <> index) st.queue;
          st.error <- None; render ()))) planned;
    let controls = element page "section" in
    heading controls "h2" "Controlli della visita";
    (match st.mode with
     | Planning ->
         let ready = planned <> [] && List.for_all (fun p -> p.issues = []) planned in
         button controls "Avvia visita" (not ready) (fun () ->
           let current = schedule cfg st in
           if current <> [] && List.for_all (fun p -> p.issues = []) current then (
             st.mode <- Visiting; st.error <- None; st.actual_draft <- ""; render ()));
         if planned <> [] && not ready then
           paragraph controls "Risolvi le incompatibilità per avviare la visita."
     | Visiting ->
         (match planned with
          | [] -> ()
          | current :: _ ->
              paragraph controls ("Tappa corrente: " ^ title cfg.catalog current.step);
              paragraph controls ("Completa: orario almeno " ^ time current.starts
                ^ ". Salta: orario almeno " ^ time st.clock ^ ".");
              let actual = number controls "Orario effettivo (minuti)"
                st.actual_draft false (fun raw -> st.actual_draft <- raw) in
              button controls "Completa tappa" false (fun () ->
                advance Completed (Js.to_string actual##.value));
              button controls "Salta tappa" false (fun () ->
                advance Skipped (Js.to_string actual##.value)));
         button controls "Torna alla pianificazione" false (fun () ->
           st.mode <- Planning; st.actual_draft <- ""; st.error <- None; render ()));
    let history = element page "section" in
    heading history "h2" "Storico";
    if st.history = [] then paragraph history "Nessun avanzamento registrato.";
    let entries = element history "ol" in
    List.iter (fun h ->
      let item = element entries "li" in
      paragraph item (Printf.sprintf "%s — %s alle %s · posizione: %s"
        (title cfg.catalog h.planned.step)
        (match h.outcome with Completed -> "completata" | Skipped -> "saltata")
        (time h.actual_time) (position_name h.position_after));
      paragraph item (Printf.sprintf "Previsione al momento dell'azione: arrivo %s, attesa %d min, inizio %s, fine %s"
        (time h.planned.arrival) h.planned.waiting
        (time h.planned.starts) (time h.planned.finishes));
      List.iter (fun issue -> paragraph item (issue_text issue)) h.planned.issues)
      st.history
  and fail message = st.error <- Some message; render ()
  and move index delta =
    if st.mode = Planning then (
      let a = Array.of_list st.queue in
      let other = index + delta in
      if index >= 0 && index < Array.length a && other >= 0 && other < Array.length a then (
        let saved = a.(index) in
        a.(index) <- a.(other); a.(other) <- saved;
        st.queue <- Array.to_list a; st.error <- None; render ()))
  and advance outcome raw =
    st.actual_draft <- raw;
    if st.mode = Visiting then
      match schedule cfg st, st.queue with
      | current :: _, _ :: rest ->
          (match parse raw with
           | None -> fail "Inserisci un minuto intero compreso tra 0 e 1440."
           | Some actual_time ->
               let minimum = match outcome with
                 | Completed -> current.starts
                 | Skipped -> st.clock in
               if actual_time < minimum then
                 fail ("L'orario effettivo deve essere almeno " ^ time minimum ^ ".")
               else (
                 let position_after = match outcome with
                   | Completed -> At_room current.room_id
                   | Skipped -> st.position in
                 st.history <- st.history @ [{ planned = current; outcome;
                   actual_time; position_after }];
                 st.position <- position_after; st.clock <- actual_time;
                 st.queue <- rest; st.actual_draft <- ""; st.error <- None;
                 render ()))
      | _ -> ()
  in
  render ()

open Js_of_ocaml

type room = {
  room_id : string;
  name : string;
  theme : string;
  recommended_minutes : int;
  opens_at : int;
  closes_at : int;
}

type session = {
  session_id : string;
  title : string;
  theme : string;
  room_id : string;
  starts_at : int;
  duration_minutes : int;
}

type catalog = { rooms : room list; sessions : session list }
type step = Room of string | Session of string
type mode = Planning | Visiting
type transfer = { from_position : string; to_position : string; minutes : int }

type scheduled_step = {
  step : step;
  room_id : string;
  travel : int;
  arrival : int;
  waiting : int;
  start_time : int;
  end_time : int;
  issues : string list;
}

type outcome = Completed | Skipped
type history_entry = {
  scheduled : scheduled_step;
  outcome : outcome;
  actual_time : int;
  position_after : string;
}

type config = {
  catalog : catalog;
  entrance : string;
  transfers : transfer list;
  entry_time : int;
  exit_time : int;
  initial_steps : step list;
}

type state = {
  mutable mode : mode;
  mutable queue : step list;
  mutable entry_time : int;
  mutable exit_time : int;
  mutable anchor_position : string;
  mutable anchor_time : int;
  mutable history : history_entry list;
  mutable theme_filter : string;
  mutable actual_text : string;
  mutable error : string option;
}

let clock n =
  let day = n / 1440 in
  let minute = n mod 1440 in
  let base = Printf.sprintf "%02d:%02d" (minute / 60) (minute mod 60) in
  if day = 0 then base else Printf.sprintf "%s (+%d g)" base day

let room (cfg : config) id =
  List.find (fun (r : room) -> r.room_id = id) cfg.catalog.rooms

let session (cfg : config) id =
  List.find (fun (s : session) -> s.session_id = id) cfg.catalog.sessions

let title cfg = function
  | Room id -> "Sala: " ^ (room cfg id).name
  | Session id -> "Sessione: " ^ (session cfg id).title

let position_name cfg id =
  if id = cfg.entrance then "Ingresso"
  else (room cfg id).name

let transfer cfg source destination =
  (List.find
     (fun t -> t.from_position = source && t.to_position = destination)
     cfg.transfers).minutes

let validate (cfg : config) =
  let require test message = if not test then invalid_arg message in
  let time t = t >= 0 && t <= 1440 in
  let unique values =
    List.length values = List.length (List.sort_uniq String.compare values)
  in
  let room_ids = List.map (fun (r : room) -> r.room_id) cfg.catalog.rooms in
  let session_ids = List.map (fun (s : session) -> s.session_id) cfg.catalog.sessions in
  require (cfg.entrance <> "") "Identificativo ingresso vuoto.";
  require (unique room_ids && unique session_ids) "Identificativi duplicati nel catalogo.";
  require (not (List.mem cfg.entrance room_ids)) "Ingresso e sale devono avere identificativi distinti.";
  require (time cfg.entry_time && time cfg.exit_time && cfg.entry_time <= cfg.exit_time)
    "Intervallo ingresso/uscita non valido (0–1440 minuti).";
  List.iter (fun (r : room) ->
    require (r.room_id <> "" && r.name <> "") "Sala senza identificativo o nome.";
    require (r.recommended_minutes > 0 && r.recommended_minutes <= 1440)
      "Durata sala non valida.";
    require (time r.opens_at && time r.closes_at && r.opens_at <= r.closes_at)
      "Apertura sala non valida.") cfg.catalog.rooms;
  List.iter (fun (s : session) ->
    require (s.session_id <> "" && s.title <> "") "Sessione senza identificativo o titolo.";
    require (List.mem s.room_id room_ids) "Sala ospitante inesistente.";
    require (time s.starts_at && s.duration_minutes > 0 && s.duration_minutes <= 1440)
      "Orario o durata sessione non validi.") cfg.catalog.sessions;
  let positions = cfg.entrance :: room_ids in
  List.iter (fun t ->
    require (List.mem t.from_position positions && List.mem t.to_position positions)
      "Posizione sconosciuta nella matrice.";
    require (t.minutes >= 0 && t.minutes <= 1440) "Trasferimento non valido.";
    require (t.from_position <> t.to_position || t.minutes = 0)
      "Il trasferimento nella stessa posizione deve valere zero.") cfg.transfers;
  List.iter (fun a -> List.iter (fun b ->
    let matches = List.filter
      (fun t -> t.from_position = a && t.to_position = b) cfg.transfers in
    require (List.length matches = 1) "Matrice incompleta o con coppie duplicate.") positions) positions;
  List.iter (function
    | Room id -> require (List.mem id room_ids) "Tappa iniziale: sala inesistente."
    | Session id -> require (List.mem id session_ids) "Tappa iniziale: sessione inesistente.")
    cfg.initial_steps;
  require (List.length cfg.initial_steps = List.length (List.sort_uniq compare cfg.initial_steps))
    "Tappe iniziali duplicate."

let schedule cfg st =
  let initial_position, initial_time =
    if st.history = [] then cfg.entrance, st.entry_time
    else st.anchor_position, st.anchor_time
  in
  let rec loop position time = function
    | [] -> []
    | step :: rest ->
        let destination, duration, fixed = match step with
          | Room id -> let r = room cfg id in id, r.recommended_minutes, None
          | Session id -> let s = session cfg id in s.room_id, s.duration_minutes, Some s.starts_at
        in
        let r = room cfg destination in
        let travel = transfer cfg position destination in
        let arrival = time + travel in
        let start_time = match fixed with
          | None -> max arrival r.opens_at
          | Some fixed_time -> max arrival fixed_time
        in
        let end_time = start_time + duration in
        let issues = ref [] in
        let flag condition message = if condition then issues := message :: !issues in
        (match fixed with
         | None -> ()
         | Some fixed_time ->
             flag (arrival > fixed_time) "Arrivo successivo all'inizio della sessione.";
             flag (fixed_time < r.opens_at || fixed_time + duration > r.closes_at)
               "La sessione fissa non rientra nell'apertura della sala ospitante.");
        flag (start_time < r.opens_at || end_time > r.closes_at)
          "La tappa calcolata non rientra nell'apertura della sala.";
        flag (end_time > st.exit_time) "Fine successiva all'uscita desiderata.";
        let item = { step; room_id = destination; travel; arrival;
          waiting = start_time - arrival; start_time; end_time;
          issues = List.rev !issues } in
        item :: loop destination end_time rest
  in
  loop initial_position initial_time st.queue

let document = Dom_html.document
let append parent child = Dom.appendChild parent child
let element tag = document##createElement (Js.string tag)
let text parent value = append parent (document##createTextNode (Js.string value))
let node parent tag value =
  let e = element tag in
  text e value;
  append parent e;
  e
let attr e name value = e##setAttribute (Js.string name) (Js.string value)
let clear e = e##.textContent := Js.some (Js.string "")

let button parent label disabled action =
  let b = Dom_html.createButton document in
  b##.type_ := Js.string "button";
  b##.disabled := Js.bool disabled;
  text b label;
  b##.onclick := Dom_html.handler (fun _ -> action (); Js._false);
  append parent b

let number_input parent label value disabled change =
  let wrapper = element "label" in
  text wrapper (label ^ " ");
  let input = Dom_html.createInput document in
  input##.type_ := Js.string "number";
  input##.value := Js.string value;
  input##.disabled := Js.bool disabled;
  attr input "min" "0";
  attr input "max" "1440";
  attr input "step" "1";
  input##.onchange := Dom_html.handler (fun _ -> change (Js.to_string input##.value); Js._false);
  append wrapper input;
  append parent wrapper;
  input

let parse_minute value =
  match int_of_string_opt (String.trim value) with
  | Some n when n >= 0 && n <= 1440 -> Some n
  | _ -> None

let move index direction xs =
  let a = Array.of_list xs in
  let destination = index + direction in
  if index >= 0 && index < Array.length a && destination >= 0 && destination < Array.length a then (
    let old = a.(index) in
    a.(index) <- a.(destination);
    a.(destination) <- old);
  Array.to_list a

let mount root cfg =
  clear root;
  try
    validate cfg;
    let st = { mode = Planning; queue = cfg.initial_steps;
      entry_time = cfg.entry_time; exit_time = cfg.exit_time;
      anchor_position = cfg.entrance; anchor_time = cfg.entry_time;
      history = []; theme_filter = ""; actual_text = ""; error = None } in
    let used step =
      List.mem step st.queue ||
      List.exists (fun h -> h.scheduled.step = step) st.history
    in
    let rec render () =
      clear root;
      ignore (node root "h1" "Guida museale");
      ignore (node root "p" (match st.mode with
        | Planning -> "Modalità: pianificazione"
        | Visiting -> "Modalità: visita"));
      (match st.error with
       | None -> ()
       | Some message -> let e = node root "p" message in attr e "role" "alert"; attr e "class" "error");
      let times = element "section" in
      ignore (node times "h2" "Orari generali");
      ignore (node times "p" "Inserire minuti della stessa giornata: 540 = 09:00, 600 = 10:00, 1440 = fine giornata.");
      ignore (number_input times "Ingresso" (string_of_int st.entry_time)
        (st.mode = Visiting || st.history <> [])
        (fun value ->
          if st.mode = Planning && st.history = [] then (
            (match parse_minute value with
             | Some n when n <= st.exit_time ->
                 st.entry_time <- n; st.anchor_time <- n; st.error <- None
             | _ -> st.error <- Some "Ingresso non valido o successivo all'uscita.");
            render ())));
      ignore (number_input times "Uscita desiderata" (string_of_int st.exit_time)
        (st.mode = Visiting)
        (fun value ->
          if st.mode = Planning then (
            (match parse_minute value with
             | Some n when n >= st.entry_time -> st.exit_time <- n; st.error <- None
             | _ -> st.error <- Some "Uscita non valida o precedente all'ingresso.");
            render ())));
      let origin, origin_time = if st.history = [] then cfg.entrance, st.entry_time
        else st.anchor_position, st.anchor_time in
      ignore (node times "p" (Printf.sprintf "Punto di partenza della coda: %s, %s."
        (position_name cfg origin) (clock origin_time)));
      if st.history <> [] then
        ignore (node times "p" "Ingresso bloccato: posizione e tempo dell'ultimo avanzamento sono conservati.");
      append root times;
      render_catalog ();
      let planned = schedule cfg st in
      let itinerary = element "section" in
      ignore (node itinerary "h2" "Itinerario rimanente");
      if planned = [] then
        ignore (node itinerary "p" (if st.mode = Visiting || st.history <> []
          then "Visita terminata: nessuna tappa rimanente." else "Itinerario vuoto."));
      let list = element "ol" in
      List.iteri (fun index item ->
        let li = element "li" in
        if st.mode = Visiting && index = 0 then (
          attr li "class" "current";
          ignore (node li "strong" "Tappa corrente"));
        render_item li item;
        button li "↑ Su" (st.mode = Visiting || index = 0)
          (fun () -> edit (fun () -> st.queue <- move index (-1) st.queue));
        button li "↓ Giù" (st.mode = Visiting || index = List.length planned - 1)
          (fun () -> edit (fun () -> st.queue <- move index 1 st.queue));
        button li "Rimuovi" (st.mode = Visiting)
          (fun () -> edit (fun () -> st.queue <- List.filteri (fun i _ -> i <> index) st.queue));
        append list li) planned;
      append itinerary list;
      append root itinerary;
      let controls = element "section" in
      ignore (node controls "h2" "Controlli visita");
      (match st.mode with
       | Planning ->
           let valid = planned <> [] && List.for_all (fun p -> p.issues = []) planned in
           button controls "Avvia / riprendi visita" (not valid)
             (fun () ->
               let now = schedule cfg st in
               if st.mode = Planning && now <> [] && List.for_all (fun p -> p.issues = []) now then (
                 st.mode <- Visiting; st.actual_text <- ""; st.error <- None; render ()));
           if planned <> [] && not valid then
             ignore (node controls "p" "Correggere le incompatibilità prima di avviare o riprendere.")
       | Visiting ->
           button controls "Torna alla pianificazione" false
             (fun () -> st.mode <- Planning; st.actual_text <- ""; st.error <- None; render ());
           (match planned with
            | [] -> ()
            | current :: _ ->
                ignore (node controls "p" ("Corrente: " ^ title cfg current.step));
                let default_time = if st.actual_text = "" then string_of_int current.start_time else st.actual_text in
                let input = number_input controls "Orario effettivo (minuti)" default_time false
                  (fun value -> st.actual_text <- value) in
                ignore (node controls "p" (Printf.sprintf
                  "Completa: almeno %s. Salta: almeno %s; il salto non cambia posizione."
                  (clock current.start_time) (clock origin_time)));
                button controls "Completa" false
                  (fun () -> advance Completed (Js.to_string input##.value));
                button controls "Salta" false
                  (fun () -> advance Skipped (Js.to_string input##.value))));
      append root controls;
      render_history ()
    and edit action =
      if st.mode = Planning then (action (); st.error <- None; render ())
    and render_item parent item =
      ignore (node parent "h3" (title cfg item.step));
      ignore (node parent "p" (Printf.sprintf
        "%s · trasferimento %d min · arrivo %s · attesa %d min · inizio %s · fine %s"
        (position_name cfg item.room_id) item.travel (clock item.arrival)
        item.waiting (clock item.start_time) (clock item.end_time)));
      if item.issues <> [] then (
        let issues = element "ul" in
        attr issues "class" "error";
        List.iter (fun message -> ignore (node issues "li" message)) item.issues;
        append parent issues)
    and render_catalog () =
      let section = element "section" in
      ignore (node section "h2" "Catalogo");
      let label = element "label" in
      text label "Tema ";
      let select = Dom_html.createSelect document in
      let themes = List.sort_uniq String.compare
        (List.map (fun (r : room) -> r.theme) cfg.catalog.rooms @
         List.map (fun (s : session) -> s.theme) cfg.catalog.sessions) in
      List.iter (fun (value, caption) ->
        let option = Dom_html.createOption document in
        option##.value := Js.string value;
        option##.selected := Js.bool (st.theme_filter = value);
        text option caption;
        append select option)
        (("", "Tutti i temi") :: List.map (fun t -> t, t) (List.filter ((<>) "") themes));
      select##.onchange := Dom_html.handler (fun _ ->
        st.theme_filter <- Js.to_string select##.value; render (); Js._false);
      append label select;
      append section label;
      let matches theme = st.theme_filter = "" || st.theme_filter = theme in
      let add parent step =
        let taken = used step in
        button parent (if taken then "Già presente / nello storico" else "Aggiungi")
          (taken || st.mode = Visiting)
          (fun () -> if not (used step) then edit (fun () -> st.queue <- st.queue @ [step]))
      in
      ignore (node section "h3" "Sale");
      List.iter (fun (r : room) -> if matches r.theme then (
        let article = element "article" in
        ignore (node article "h4" r.name);
        ignore (node article "p" (Printf.sprintf "%s · durata %d min · apertura %s–%s"
          r.theme r.recommended_minutes (clock r.opens_at) (clock r.closes_at)));
        add article (Room r.room_id);
        append section article)) cfg.catalog.rooms;
      ignore (node section "h3" "Sessioni guidate");
      List.iter (fun (s : session) -> if matches s.theme then (
        let host = room cfg s.room_id in
        let article = element "article" in
        ignore (node article "h4" s.title);
        ignore (node article "p" (Printf.sprintf
          "%s · %s · inizio fisso %s · durata %d min · fine %s · apertura sala %s–%s"
          s.theme host.name (clock s.starts_at) s.duration_minutes
          (clock (s.starts_at + s.duration_minutes)) (clock host.opens_at) (clock host.closes_at)));
        add article (Session s.session_id);
        append section article)) cfg.catalog.sessions;
      append root section
    and advance outcome value =
      if st.mode = Visiting then (
        st.actual_text <- value;
        match schedule cfg st, parse_minute value with
        | [], _ -> ()
        | _, None -> st.error <- Some "Inserire un minuto intero tra 0 e 1440."; render ()
        | current :: _, Some actual_time ->
            let last_time = if st.history = [] then st.entry_time else st.anchor_time in
            let minimum = match outcome with Completed -> current.start_time | Skipped -> last_time in
            if actual_time < minimum then (
              st.error <- Some ("Orario effettivo richiesto: almeno " ^ clock minimum ^ "."); render ())
            else (
              let position_after = match outcome with
                | Completed -> current.room_id
                | Skipped -> if st.history = [] then cfg.entrance else st.anchor_position
              in
              st.queue <- List.tl st.queue;
              st.anchor_time <- actual_time;
              st.anchor_position <- position_after;
              st.history <- st.history @ [{ scheduled = current; outcome; actual_time; position_after }];
              st.actual_text <- "";
              st.error <- None;
              render ()))
    and render_history () =
      let section = element "section" in
      ignore (node section "h2" "Storico");
      if st.history = [] then ignore (node section "p" "Nessun avanzamento registrato.");
      let completed = List.fold_left (fun n h -> if h.outcome = Completed then n + 1 else n) 0 st.history in
      ignore (node section "p" (Printf.sprintf "Completate: %d · saltate: %d"
        completed (List.length st.history - completed)));
      let list = element "ol" in
      List.iter (fun h ->
        let li = element "li" in
        ignore (node li "h3" (title cfg h.scheduled.step));
        ignore (node li "p" (Printf.sprintf "%s alle %s · posizione successiva: %s"
          (match h.outcome with Completed -> "Completata" | Skipped -> "Saltata")
          (clock h.actual_time) (position_name cfg h.position_after)));
        let details = element "details" in
        ignore (node details "summary" "Pianificazione al momento dell'avanzamento");
        render_item details h.scheduled;
        append li details;
        append list li) st.history;
      append section list;
      append root section
    in
    render ()
  with Invalid_argument message ->
    clear root;
    let error = node root "p" ("Configurazione non valida: " ^ message) in
    attr error "role" "alert"

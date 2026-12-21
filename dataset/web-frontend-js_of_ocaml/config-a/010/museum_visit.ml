open Js_of_ocaml

type room = { id : string; name : string; theme : string; duration : int; opens : int; closes : int }
type session = { id : string; title : string; theme : string; room_id : string; starts : int; duration : int }
type stop = Room of string | Session of string
type mode = Planning | Visiting
type schedule = { stop : stop; arrival : int; wait : int; start_time : int; finish : int; issues : string list }
type outcome = Completed | Skipped
type history_entry = { stop : stop; outcome : outcome; actual_time : int }
type config = { rooms : room list; sessions : session list; entrance : string; transfers : (string * string * int) list; entry_time : int; exit_time : int }

type state = { mutable queue : stop list; mutable history : history_entry list; mutable mode : mode; mutable entry : int; mutable exit : int; mutable position : string; mutable last_time : int; mutable advanced : bool; mutable theme_filter : string; mutable actual : string; mutable error : string }

let clock n = Printf.sprintf "%02d:%02d" (n / 60) (n mod 60)
let parse_time s =
  match String.split_on_char ':' s with
  | [h; m] -> (try let h = int_of_string h and m = int_of_string m in if h >= 0 && h < 24 && m >= 0 && m < 60 then Some (h * 60 + m) else None with Failure _ -> None)
  | _ -> None

let validate c =
  let unique xs = List.length xs = List.length (List.sort_uniq String.compare xs) in
  let valid_time n = n >= 0 && n < 1440 in
  if not (unique (List.map (fun (r : room) -> r.id) c.rooms)) || not (unique (List.map (fun (s : session) -> s.id) c.sessions)) then invalid_arg "Identificativi duplicati";
  if List.exists (fun (r : room) -> r.id = c.entrance || r.duration <= 0 || not (valid_time r.opens) || r.closes > 1440 || r.opens >= r.closes) c.rooms then invalid_arg "Sala non valida";
  if List.exists (fun (s : session) -> s.duration <= 0 || not (valid_time s.starts) || not (List.exists (fun (r : room) -> r.id = s.room_id) c.rooms)) c.sessions then invalid_arg "Sessione non valida";
  if not (valid_time c.entry_time && valid_time c.exit_time) || c.exit_time < c.entry_time then invalid_arg "Orari generali non validi";
  let positions = c.entrance :: List.map (fun (r : room) -> r.id) c.rooms in
  List.iter (fun a -> List.iter (fun b -> match List.filter (fun (x,y,_) -> x = a && y = b) c.transfers with [(_,_,n)] when n >= 0 && (a <> b || n = 0) -> () | _ -> invalid_arg "Matrice dei trasferimenti incompleta o non valida") positions) positions

let mount root config =
  validate config;
  let state = { queue = []; history = []; mode = Planning; entry = config.entry_time; exit = config.exit_time; position = config.entrance; last_time = config.entry_time; advanced = false; theme_filter = ""; actual = ""; error = "" } in
  let room id = List.find (fun (r : room) -> r.id = id) config.rooms in
  let session id = List.find (fun (s : session) -> s.id = id) config.sessions in
  let stop_room = function Room id -> room id | Session id -> room (session id).room_id in
  let label = function Room id -> (room id).name | Session id -> (session id).title in
  let transfer a b = let (_,_,n) = List.find (fun (x,y,_) -> x = a && y = b) config.transfers in n in
  let schedule () =
    let rec loop time position = function
      | [] -> []
      | stop :: rest ->
        let r = stop_room stop in
        let arrival = time + transfer position r.id in
        let start_time, duration, issues = match stop with
          | Room _ -> let start_time = max arrival r.opens in start_time, r.duration, (if start_time + r.duration > r.closes then ["Fuori dall'orario di apertura della sala"] else [])
          | Session id -> let s = session id in let start_time = max arrival s.starts in
            let issues = (if arrival > s.starts then ["Arrivo dopo l'inizio della sessione"] else []) @ (if s.starts < r.opens || s.starts + s.duration > r.closes || start_time + s.duration > r.closes then ["Sessione fuori dall'orario di apertura della sala"] else []) in
            start_time, s.duration, issues
        in
        let finish = start_time + duration in
        let issues = issues @ (if finish > state.exit then ["Termina dopo l'uscita scelta"] else []) in
        { stop; arrival; wait = start_time - arrival; start_time; finish; issues } :: loop finish r.id rest
    in loop state.last_time state.position state.queue
  in
  let document = Dom_html.document in
  let make tag = document##createElement (Js.string tag) in
  let add parent child = Dom.appendChild parent child in
  let text parent value = Dom.appendChild parent (document##createTextNode (Js.string value)) in
  let element parent tag value = let e = make tag in text e value; add parent e; e in
  let button parent caption disabled action =
    let b = Dom_html.createButton document in b##.textContent := Js.some (Js.string caption); b##.disabled := Js.bool disabled;
    b##.onclick := Dom_html.handler (fun _ -> action (); Js._false); add parent b
  in
  let rec render () =
    root##.textContent := Js.some (Js.string "");
    ignore (element root "h1" "Guida alla visita");
    let general = make "section" in add root general; ignore (element general "h2" "Orari");
    let time_input caption value disabled on_change =
      let l = make "label" in text l caption; let i = Dom_html.createInput document in i##._type := Js.string "time"; i##.value := Js.string (clock value); i##.disabled := Js.bool disabled;
      i##.onchange := Dom_html.handler (fun _ -> (match parse_time (Js.to_string i##.value) with Some n -> on_change n | None -> state.error <- "Inserire un orario valido"); render (); Js._false); add l i; add general l
    in
    time_input "Ingresso " state.entry (state.mode = Visiting || state.advanced) (fun n -> if n <= state.exit then (state.entry <- n; state.last_time <- n; state.error <- "") else state.error <- "L'ingresso deve precedere l'uscita");
    time_input "Uscita desiderata " state.exit (state.mode = Visiting) (fun n -> if n >= state.entry then (state.exit <- n; state.error <- "") else state.error <- "L'uscita deve seguire l'ingresso");
    if state.advanced then ignore (element general "p" ("Punto di partenza corrente: " ^ (if state.position = config.entrance then "ingresso" else (room state.position).name) ^ " alle " ^ clock state.last_time));
    if state.error <> "" then (let e = element root "p" state.error in e##.className := Js.string "error");
    let catalog = make "section" in add root catalog; ignore (element catalog "h2" "Catalogo");
    let themes = List.sort_uniq String.compare (List.map (fun (r : room) -> r.theme) config.rooms @ List.map (fun (s : session) -> s.theme) config.sessions) in
    let select = Dom_html.createSelect document in
    List.iter (fun v -> let o = Dom_html.createOption document in o##.value := Js.string v; o##.text := Js.string (if v = "" then "Tutti i temi" else v); o##.selected := Js.bool (v = state.theme_filter); add select o) ("" :: themes);
    select##.onchange := Dom_html.handler (fun _ -> state.theme_filter <- Js.to_string select##.value; render (); Js._false); add catalog select;
    let list = make "ul" in add catalog list;
    let catalog_item stop theme description = if state.theme_filter = "" || state.theme_filter = theme then (
      let li = make "li" in add list li; text li description;
      let used = List.mem stop state.queue || List.exists (fun h -> h.stop = stop) state.history in
      button li (if used then "Già presente" else "Aggiungi") (used || state.mode = Visiting) (fun () -> state.queue <- state.queue @ [stop]; state.error <- ""; render ())) in
    List.iter (fun (r : room) -> catalog_item (Room r.id) r.theme (Printf.sprintf "%s — %s, %d min, %s–%s " r.name r.theme r.duration (clock r.opens) (clock r.closes))) config.rooms;
    List.iter (fun (s : session) -> catalog_item (Session s.id) s.theme (Printf.sprintf "%s — %s, %s, %d min, inizio %s " s.title s.theme (room s.room_id).name s.duration (clock s.starts))) config.sessions;
    let itinerary = make "section" in add root itinerary; ignore (element itinerary "h2" (if state.mode = Visiting then "Percorso rimanente" else "Itinerario"));
    let plans = schedule () in
    if plans = [] then ignore (element itinerary "p" (if state.advanced then "Visita terminata." else "Nessuna tappa in programma."));
    let ol = make "ol" in add itinerary ol;
    List.iteri (fun index p ->
      let li = make "li" in add ol li;
      text li (Printf.sprintf "%s — arrivo %s, attesa %d min, inizio %s, fine %s " (label p.stop) (clock p.arrival) p.wait (clock p.start_time) (clock p.finish));
      List.iter (fun issue -> let e = element li "span" (" ⚠ " ^ issue) in e##.className := Js.string "error") p.issues;
      let move delta = let a = Array.of_list state.queue in let j = index + delta in let x = a.(index) in a.(index) <- a.(j); a.(j) <- x; state.queue <- Array.to_list a; render () in
      button li "Su" (state.mode = Visiting || index = 0) (fun () -> move (-1));
      button li "Giù" (state.mode = Visiting || index = List.length state.queue - 1) (fun () -> move 1);
      button li "Rimuovi" (state.mode = Visiting) (fun () -> state.queue <- List.filteri (fun i _ -> i <> index) state.queue; render ())
    ) plans;
    let controls = make "section" in add root controls; ignore (element controls "h2" "Visita");
    (match state.mode with
     | Planning -> button controls "Avvia visita" (plans = [] || List.exists (fun p -> p.issues <> []) plans) (fun () -> state.mode <- Visiting; state.error <- ""; state.actual <- clock state.last_time; render ())
     | Visiting ->
       button controls "Torna alla pianificazione" false (fun () -> state.mode <- Planning; state.error <- ""; render ());
       (match plans with [] -> ignore (element controls "p" "Visita terminata.") | current :: _ ->
         ignore (element controls "p" ("Tappa corrente: " ^ label current.stop));
         let l = make "label" in text l "Orario effettivo "; let input = Dom_html.createInput document in input##._type := Js.string "time"; input##.value := Js.string state.actual;
         input##.oninput := Dom_html.handler (fun _ -> state.actual <- Js.to_string input##.value; Js._true); add l input; add controls l;
         let advance outcome = match parse_time state.actual with
           | None -> state.error <- "Inserire un orario effettivo valido"; render ()
           | Some t when t < state.last_time || (outcome = Completed && t < current.start_time) -> state.error <- (if outcome = Completed then "Il completamento non può precedere l'inizio calcolato o l'ultimo avanzamento" else "Il salto non può precedere l'ultimo avanzamento"); render ()
           | Some t -> state.queue <- List.tl state.queue; state.history <- state.history @ [{ stop = current.stop; outcome; actual_time = t }]; state.last_time <- t; state.advanced <- true; if outcome = Completed then state.position <- (stop_room current.stop).id; state.error <- ""; render ()
         in button controls "Completa" false (fun () -> advance Completed); button controls "Salta" false (fun () -> advance Skipped)));
    let history = make "section" in add root history; ignore (element history "h2" "Storico");
    if state.history = [] then ignore (element history "p" "Nessun avanzamento registrato.") else (
      let ul = make "ul" in add history ul;
      List.iter (fun h -> ignore (element ul "li" (Printf.sprintf "%s — %s alle %s" (label h.stop) (match h.outcome with Completed -> "completata" | Skipped -> "saltata") (clock h.actual_time)))) state.history)
  in render ()

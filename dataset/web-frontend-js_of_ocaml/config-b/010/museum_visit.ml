open Js_of_ocaml

type room = {
  id : string; name : string; theme : string; duration : int;
  opens : int; closes : int;
}
type session = {
  id : string; title : string; theme : string; room_id : string;
  starts : int; duration : int;
}
type stop = Room of string | Session of string
type mode = Planning | Visiting
type outcome = Completed | Skipped
type history_entry = { stop : stop; outcome : outcome; actual_time : int }
type scheduled_stop = {
  stop : stop; arrival : int; waiting : int; start_time : int;
  end_time : int; problems : string list;
}
type config = {
  rooms : room list; sessions : session list; entry_position : string;
  transfers : (string * string * int) list; entry_time : int; exit_time : int;
}
type state = {
  config : config;
  mutable mode : mode;
  mutable queue : stop list;
  mutable history : history_entry list;
  mutable entry_time : int;
  mutable exit_time : int;
  mutable position : string;
  mutable actual_time : int;
  mutable advanced : bool;
  mutable theme : string;
  mutable message : string;
}

let valid_time t = t >= 0 && t < 1440
let unique ids =
  let rec loop seen = function
    | [] -> true
    | x :: xs -> not (List.mem x seen) && loop (x :: seen) xs
  in loop [] ids

let validate c =
  let require b message = if not b then invalid_arg ("Museum_visit: " ^ message) in
  let room_ids = List.map (fun (r : room) -> r.id) c.rooms in
  let session_ids = List.map (fun (s : session) -> s.id) c.sessions in
  require (unique room_ids && unique session_ids) "identificativi duplicati";
  require (not (List.mem c.entry_position room_ids)) "ingresso coincidente con una sala";
  require (valid_time c.entry_time && valid_time c.exit_time && c.entry_time <= c.exit_time) "orari generali non validi";
  List.iter (fun (r : room) ->
    require (r.id <> "" && r.duration > 0 && valid_time r.opens && r.closes > r.opens && r.closes <= 1440) "sala non valida") c.rooms;
  List.iter (fun (s : session) ->
    require (s.id <> "" && List.mem s.room_id room_ids && valid_time s.starts && s.duration > 0 && s.duration <= 1440) "sessione non valida") c.sessions;
  let positions = c.entry_position :: room_ids in
  require (c.entry_position <> "") "ingresso vuoto";
  let pairs = List.map (fun (a,b,_) -> (a,b)) c.transfers in
  require (unique pairs) "trasferimento duplicato";
  List.iter (fun (a,b,n) ->
    require (List.mem a positions && List.mem b positions && n >= 0 && n <= 1440 && (a <> b || n = 0)) "trasferimento non valido") c.transfers;
  List.iter (fun a -> List.iter (fun b ->
    require (List.mem (a,b) pairs) "matrice dei trasferimenti incompleta") positions) positions

let find_room c id = List.find (fun (r : room) -> r.id = id) c.rooms
let find_session c id = List.find (fun (s : session) -> s.id = id) c.sessions
let stop_room c = function Room id -> id | Session id -> (find_session c id).room_id
let label c = function Room id -> (find_room c id).name | Session id -> (find_session c id).title
let transfer c a b =
  let (_,_,n) = List.find (fun (x,y,_) -> x = a && y = b) c.transfers in n

let schedule s =
  let rec loop pos time acc = function
    | [] -> List.rev acc
    | stop :: rest ->
      let room_id = stop_room s.config stop in
      let room = find_room s.config room_id in
      let arrival = time + transfer s.config pos room_id in
      let start_time, duration, initial = match stop with
        | Room _ -> (max arrival room.opens, room.duration, [])
        | Session id ->
          let session = find_session s.config id in
          (max arrival session.starts, session.duration,
           if arrival > session.starts then ["Arrivo dopo l'inizio della sessione"] else [])
      in
      let end_time = start_time + duration in
      let problems = initial @
        (if start_time < room.opens || end_time > room.closes then ["Fuori dall'orario di apertura della sala"] else []) @
        (if end_time > s.exit_time then ["Termina dopo l'uscita desiderata"] else []) in
      let item = { stop; arrival; waiting = start_time - arrival; start_time; end_time; problems } in
      loop room_id end_time (item :: acc) rest
  in loop s.position s.actual_time [] s.queue

let escape text =
  let b = Buffer.create (String.length text) in
  String.iter (function
    | '&' -> Buffer.add_string b "&amp;" | '<' -> Buffer.add_string b "&lt;"
    | '>' -> Buffer.add_string b "&gt;" | '"' -> Buffer.add_string b "&quot;"
    | '\'' -> Buffer.add_string b "&#39;" | c -> Buffer.add_char b c) text;
  Buffer.contents b
let time t = Printf.sprintf "%02d:%02d" (t / 60) (t mod 60)
let parse_time text =
  if String.length text <> 5 || text.[2] <> ':' then None else
  try
    let digit i = let n = Char.code text.[i] - Char.code '0' in if n < 0 || n > 9 then raise Exit else n in
    let h = digit 0 * 10 + digit 1 and m = digit 3 * 10 + digit 4 in
    if h < 24 && m < 60 then Some (h * 60 + m) else None
  with Exit -> None
let button id text disabled =
  Printf.sprintf "<button type=\"button\" id=\"%s\"%s>%s</button>" id (if disabled then " disabled" else "") (escape text)
let input id value disabled =
  Printf.sprintf "<input type=\"time\" id=\"%s\" value=\"%s\"%s>" id (time value) (if disabled then " disabled" else "")
let replace_at i x xs = List.mapi (fun j y -> if i = j then x else y) xs
let remove_at i xs = List.filteri (fun j _ -> i <> j) xs
let swap i j xs =
  let a = List.nth xs i and b = List.nth xs j in
  replace_at j a (replace_at i b xs)

let mount root config =
  validate config;
  let s = { config; mode = Planning; queue = []; history = []; entry_time = config.entry_time;
    exit_time = config.exit_time; position = config.entry_position; actual_time = config.entry_time;
    advanced = false; theme = ""; message = "" } in
  let document = Dom_html.document in
  let get id = Js.Opt.to_option (document##getElementById (Js.string id)) in
  let rec render () =
    let plan = schedule s in
    let bad = List.exists (fun x -> x.problems <> []) plan in
    let planning = s.mode = Planning in
    let used stop = List.mem stop s.queue || List.exists (fun h -> h.stop = stop) s.history in
    let themes = List.sort_uniq String.compare
      (List.map (fun (r : room) -> r.theme) config.rooms @ List.map (fun (x : session) -> x.theme) config.sessions) in
    let b = Buffer.create 4096 in
    let add = Buffer.add_string b in
    add "<section class=\"museum-visit\"><h1>Guida alla visita</h1>";
    if s.message <> "" then add ("<p role=\"alert\" class=\"message\">" ^ escape s.message ^ "</p>");
    add ("<p>Modalità: " ^ (if planning then "pianificazione" else "visita") ^ ". Punto attuale: " ^
      escape (if s.position = config.entry_position then "Ingresso" else (find_room config s.position).name) ^
      " alle " ^ time s.actual_time ^ ".</p>");
    add ("<div class=\"controls\"><label>Ingresso " ^ input "mv-entry" s.entry_time (not planning || s.advanced) ^ "</label> ");
    add ("<label>Uscita desiderata " ^ input "mv-exit" s.exit_time (not planning) ^ "</label> ");
    if planning then add (button "mv-start" "Avvia visita" (s.queue = [] || bad))
    else add (button "mv-planning" "Torna alla pianificazione" false);
    add "</div>";
    add "<h2>Catalogo</h2><label>Tema <select id=\"mv-theme\"><option value=\"\">Tutti</option>";
    List.iteri (fun i theme -> add (Printf.sprintf "<option value=\"%d\"%s>%s</option>" i (if s.theme = theme then " selected" else "") (escape theme))) themes;
    add "</select></label><ul>";
    List.iteri (fun i (r : room) -> if s.theme = "" || s.theme = r.theme then
      add (Printf.sprintf "<li><strong>Sala: %s</strong> — %s; %d min; %s–%s %s</li>"
        (escape r.name) (escape r.theme) r.duration (time r.opens) (time r.closes)
        (button ("mv-room-" ^ string_of_int i) (if used (Room r.id) then "Già presente" else "Aggiungi") (not planning || used (Room r.id))))) config.rooms;
    List.iteri (fun i (x : session) -> if s.theme = "" || s.theme = x.theme then
      add (Printf.sprintf "<li><strong>Sessione: %s</strong> — %s; sala %s; %s–%s; %d min %s</li>"
        (escape x.title) (escape x.theme) (escape (find_room config x.room_id).name) (time x.starts) (time (x.starts + x.duration)) x.duration
        (button ("mv-session-" ^ string_of_int i) (if used (Session x.id) then "Già presente" else "Aggiungi") (not planning || used (Session x.id))))) config.sessions;
    add "</ul><h2>Itinerario rimanente</h2>";
    if plan = [] then add (if s.advanced then "<p>Visita terminata.</p>" else "<p>Nessuna tappa in programma.</p>")
    else begin
      add "<ol>";
      List.iteri (fun i p ->
        add (Printf.sprintf "<li%s><strong>%s%s</strong> — arrivo %s; attesa %d min; inizio %s; fine %s"
          (if p.problems <> [] then " class=\"incompatible\"" else "")
          (if i = 0 && not planning then "Tappa corrente: " else "") (escape (label config p.stop))
          (time p.arrival) p.waiting (time p.start_time) (time p.end_time));
        if p.problems <> [] then add ("<p role=\"status\">Incompatibilità: " ^ escape (String.concat "; " p.problems) ^ "</p>");
        if planning then begin
          add (" " ^ button ("mv-up-" ^ string_of_int i) "Su" (i = 0));
          add (" " ^ button ("mv-down-" ^ string_of_int i) "Giù" (i = List.length plan - 1));
          add (" " ^ button ("mv-remove-" ^ string_of_int i) "Rimuovi" false)
        end;
        add "</li>") plan;
      add "</ol>"
    end;
    if not planning && plan <> [] then begin
      add ("<div class=\"controls\"><label>Orario effettivo " ^ input "mv-actual" s.actual_time false ^ "</label> ");
      add (button "mv-complete" "Completa tappa" false ^ " " ^ button "mv-skip" "Salta tappa" false ^ "</div>");
      add "<p>Per completare, l'orario deve essere almeno l'inizio calcolato e non precedente all'ultimo avanzamento. Per saltare basta non precedere l'ultimo avanzamento.</p>"
    end;
    add "<h2>Storico</h2>";
    if s.history = [] then add "<p>Nessun avanzamento registrato.</p>" else begin
      add "<ol>";
      List.iter (fun h -> add (Printf.sprintf "<li>%s — %s alle %s</li>" (escape (label config h.stop))
        (match h.outcome with Completed -> "completata" | Skipped -> "saltata") (time h.actual_time))) s.history;
      add "</ol>"
    end;
    add "</section>";
    root##.innerHTML := Js.string (Buffer.contents b);
    let on id event f = match get id with
      | None -> ()
      | Some el -> ignore (Dom_html.addEventListener el event (Dom_html.handler (fun _ -> f (); Js._true)) Js._false)
    in
    let click id f = on id Dom_html.Event.click f in
    let change id f = on id Dom_html.Event.change f in
    let value id = match get id with
      | None -> ""
      | Some el -> match Js.Opt.to_option (Dom_html.CoerceTo.input el) with
        | None -> "" | Some input -> Js.to_string input##.value in
    let update f = s.message <- ""; f (); render () in
    change "mv-theme" (fun () ->
      match get "mv-theme" with None -> () | Some el ->
        match Js.Opt.to_option (Dom_html.CoerceTo.select el) with None -> () | Some select ->
          let v = Js.to_string select##.value in
          s.theme <- (if v = "" then "" else try List.nth themes (int_of_string v) with _ -> ""); render ());
    change "mv-entry" (fun () -> update (fun () -> match parse_time (value "mv-entry") with
      | Some t when t <= s.exit_time && not s.advanced && planning -> s.entry_time <- t; s.actual_time <- t
      | _ -> s.message <- "L'ingresso deve essere valido e non successivo all'uscita."));
    change "mv-exit" (fun () -> update (fun () -> match parse_time (value "mv-exit") with
      | Some t when planning && t >= s.entry_time -> s.exit_time <- t
      | _ -> s.message <- "L'uscita deve essere valida e non precedente all'ingresso."));
    click "mv-start" (fun () -> update (fun () -> if s.queue <> [] && not (List.exists (fun p -> p.problems <> []) (schedule s)) then s.mode <- Visiting));
    click "mv-planning" (fun () -> update (fun () -> s.mode <- Planning));
    List.iteri (fun i (r : room) -> click ("mv-room-" ^ string_of_int i) (fun () -> update (fun () -> if s.mode = Planning && not (used (Room r.id)) then s.queue <- s.queue @ [Room r.id]))) config.rooms;
    List.iteri (fun i (x : session) -> click ("mv-session-" ^ string_of_int i) (fun () -> update (fun () -> if s.mode = Planning && not (used (Session x.id)) then s.queue <- s.queue @ [Session x.id]))) config.sessions;
    List.iteri (fun i _ ->
      click ("mv-up-" ^ string_of_int i) (fun () -> update (fun () -> if s.mode = Planning && i > 0 then s.queue <- swap i (i-1) s.queue));
      click ("mv-down-" ^ string_of_int i) (fun () -> update (fun () -> if s.mode = Planning && i + 1 < List.length s.queue then s.queue <- swap i (i+1) s.queue));
      click ("mv-remove-" ^ string_of_int i) (fun () -> update (fun () -> if s.mode = Planning then s.queue <- remove_at i s.queue))) plan;
    let advance outcome = update (fun () ->
      match s.mode, schedule s, parse_time (value "mv-actual") with
      | Visiting, p :: _, Some t when t >= s.actual_time && (outcome = Skipped || t >= p.start_time) ->
        s.queue <- List.tl s.queue;
        s.history <- s.history @ [{ stop = p.stop; outcome; actual_time = t }];
        s.actual_time <- t; s.advanced <- true;
        if outcome = Completed then s.position <- stop_room config p.stop
      | Visiting, _ :: _, _ -> s.message <- "Orario effettivo non valido o troppo anticipato."
      | _ -> ()) in
    click "mv-complete" (fun () -> advance Completed);
    click "mv-skip" (fun () -> advance Skipped)
  in render ()

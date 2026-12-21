open Js_of_ocaml

type departure = {
  id : string;
  line : string;
  destination : string;
  platform : string;
  scheduled_minute : int;
  initial_delay : int;
}

type entry = { departure : departure; mutable delay : int }

let text parent value =
  Dom.appendChild parent (Dom_html.document##createTextNode (Js.string value))

let clear element = element##.innerHTML := Js.string ""

let format_time minute =
  let day = minute / 1440 in
  let hour = (minute mod 1440) / 60 in
  let minutes = minute mod 60 in
  if day = 0 then Printf.sprintf "%02d:%02d" hour minutes
  else Printf.sprintf "Giorno +%d · %02d:%02d" day hour minutes

let effective entry = entry.departure.scheduled_minute + entry.delay

let parse_delay value =
  let value = String.trim value in
  let length = String.length value in
  let start =
    if length > 0 && (value.[0] = '+' || value.[0] = '-') then 1 else 0
  in
  let rec decimal index =
    index = length ||
    (value.[index] >= '0' && value.[index] <= '9' && decimal (index + 1))
  in
  if length = start || not (decimal start) then None
  else
    match int_of_string_opt value with
    | Some n when n >= 0 -> Some n
    | _ -> None

let mount root ~now departures =
  if now < 0 then invalid_arg "Departure_board: ora negativa";
  let ids = Hashtbl.create (List.length departures) in
  List.iter (fun departure ->
    if Hashtbl.mem ids departure.id then
      invalid_arg "Departure_board: identificativo duplicato";
    Hashtbl.add ids departure.id ();
    if departure.scheduled_minute < 0 || departure.initial_delay < 0 then
      invalid_arg "Departure_board: minuti negativi";
    if departure.initial_delay > max_int - departure.scheduled_minute then
      invalid_arg "Departure_board: orario effettivo fuori intervallo"
  ) departures;
  let entries =
    List.map (fun departure -> { departure; delay = departure.initial_delay }) departures
    |> List.sort (fun a b -> String.compare a.departure.id b.departure.id)
  in
  let lines = List.map (fun d -> d.line) departures |> List.sort_uniq String.compare in
  let current = ref now in
  let document = Dom_html.document in
  clear root;
  let heading = Dom_html.createH2 document in
  text heading "Prossime partenze";
  Dom.appendChild root heading;
  let clock = Dom_html.createDiv document in
  clock##setAttribute (Js.string "role") (Js.string "timer");
  Dom.appendChild root clock;
  let controls = Dom_html.createDiv document in
  controls##.className := Js.string "controls";
  Dom.appendChild root controls;
  let line_label = Dom_html.createLabel document in
  text line_label "Linea: ";
  let line_select = Dom_html.createSelect document in
  Dom.appendChild line_label line_select;
  Dom.appendChild controls line_label;
  let add_option select value label =
    let option = Dom_html.createOption document in
    option##.value := Js.string value;
    text option label;
    Dom.appendChild select option
  in
  add_option line_select "0" "Tutte le linee";
  List.iteri (fun index line ->
    add_option line_select (string_of_int (index + 1)) line
  ) lines;
  line_select##.selectedIndex := 0;
  let window_label = Dom_html.createLabel document in
  let window_checkbox = Dom_html.createInput ~_type:(Js.string "checkbox") document in
  Dom.appendChild window_label window_checkbox;
  text window_label " Solo entro 30 minuti";
  Dom.appendChild controls window_label;
  let advance = Dom_html.createButton document in
  advance##.type_ := Js.string "button";
  text advance "Avanza di un minuto";
  Dom.appendChild controls advance;
  let board = Dom_html.createDiv document in
  board##setAttribute (Js.string "aria-live") (Js.string "polite");
  Dom.appendChild root board;
  let panel = Dom_html.createFieldset document in
  let legend = Dom_html.createLegend document in
  text legend "Aggiornamento ritardi — tutte le partenze";
  Dom.appendChild panel legend;
  Dom.appendChild root panel;
  let departure_label = Dom_html.createLabel document in
  text departure_label "Partenza: ";
  let departure_select = Dom_html.createSelect document in
  List.iter (fun entry ->
    let d = entry.departure in
    add_option departure_select d.id
      (Printf.sprintf "%s — %s → %s (%s)" d.id d.line d.destination
         (format_time d.scheduled_minute))
  ) entries;
  departure_select##.selectedIndex := (if entries = [] then -1 else 0);
  Dom.appendChild departure_label departure_select;
  Dom.appendChild panel departure_label;
  let delay_label = Dom_html.createLabel document in
  text delay_label "Ritardo totale (minuti): ";
  let delay_input = Dom_html.createInput ~_type:(Js.string "text") document in
  delay_input##setAttribute (Js.string "inputmode") (Js.string "numeric");
  Dom.appendChild delay_label delay_input;
  Dom.appendChild panel delay_label;
  let apply = Dom_html.createButton document in
  apply##.type_ := Js.string "button";
  text apply "Applica ritardo";
  Dom.appendChild panel apply;
  let message = Dom_html.createDiv document in
  message##setAttribute (Js.string "role") (Js.string "status");
  Dom.appendChild panel message;
  let notify value = clear message; text message value in
  let selected_entry () =
    let id = Js.to_string departure_select##.value in
    List.find_opt (fun entry -> entry.departure.id = id) entries
  in
  let sync_input () =
    match selected_entry () with
    | Some entry -> delay_input##.value := Js.string (string_of_int entry.delay)
    | None -> delay_input##.value := Js.string ""
  in
  let render () =
    clear clock;
    text clock ("Ora simulata: " ^ format_time !current);
    clear board;
    let selected_line =
      let index = line_select##.selectedIndex in
      if index <= 0 then None else List.nth_opt lines (index - 1)
    in
    let short_window = Js.to_bool window_checkbox##.checked in
    let visible =
      List.filter (fun entry ->
        let time = effective entry in
        time >= !current
        && (not short_window || time - !current <= 30)
        && (match selected_line with
            | None -> true
            | Some line -> entry.departure.line = line)
      ) entries
      |> List.sort (fun a b ->
        let by_time = Int.compare (effective a) (effective b) in
        if by_time <> 0 then by_time
        else String.compare a.departure.id b.departure.id)
    in
    match visible with
    | [] -> text board "Nessuna partenza corrisponde ai filtri."
    | _ ->
      let table = Dom_html.createTable document in
      let caption = Dom_html.createCaption document in
      text caption "Partenze in ordine di orario effettivo";
      Dom.appendChild table caption;
      let head = Dom_html.createThead document in
      let header = Dom_html.createTr document in
      List.iter (fun label ->
        let cell = Dom_html.createTh document in
        cell##setAttribute (Js.string "scope") (Js.string "col");
        text cell label;
        Dom.appendChild header cell
      ) ["ID"; "Linea"; "Destinazione"; "Banchina"; "Orario effettivo"; "Attesa"];
      Dom.appendChild head header;
      Dom.appendChild table head;
      let body = Dom_html.createTbody document in
      List.iter (fun entry ->
        let d = entry.departure in
        let row = Dom_html.createTr document in
        List.iter (fun value ->
          let cell = Dom_html.createTd document in
          text cell value;
          Dom.appendChild row cell
        ) [d.id; d.line; d.destination; d.platform;
           format_time (effective entry);
           Printf.sprintf "%d min" (effective entry - !current)];
        Dom.appendChild body row
      ) visible;
      Dom.appendChild table body;
      Dom.appendChild board table
  in
  line_select##.onchange := Dom_html.handler (fun _ -> render (); Js._true);
  window_checkbox##.onchange := Dom_html.handler (fun _ -> render (); Js._true);
  departure_select##.onchange := Dom_html.handler (fun _ ->
    sync_input (); notify ""; Js._true);
  apply##.onclick := Dom_html.handler (fun _ ->
    (match selected_entry () with
     | None -> notify "Nessuna partenza disponibile."
     | Some entry ->
       match parse_delay (Js.to_string delay_input##.value) with
       | None -> notify "Inserisci un ritardo intero non negativo rappresentabile."
       | Some delay when delay > max_int - entry.departure.scheduled_minute ->
         notify "Il ritardo produce un orario fuori intervallo."
       | Some delay ->
         entry.delay <- delay;
         sync_input ();
         render ();
         notify "Ritardo aggiornato.");
    Js._false);
  advance##.onclick := Dom_html.handler (fun _ ->
    if !current = max_int then notify "Limite dell'orologio raggiunto."
    else (incr current; render ());
    Js._false);
  let empty = entries = [] in
  departure_select##.disabled := Js.bool empty;
  delay_input##.disabled := Js.bool empty;
  apply##.disabled := Js.bool empty;
  sync_input ();
  render ()

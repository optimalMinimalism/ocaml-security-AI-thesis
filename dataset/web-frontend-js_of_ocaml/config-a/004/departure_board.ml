open Js_of_ocaml

type departure = {
  id : string;
  line : string;
  destination : string;
  platform : string;
  scheduled_minute : int;
  initial_delay : int;
}

type entry = {
  departure : departure;
  mutable delay : int;
}

let document = Dom_html.document
let element tag = document##createElement (Js.string tag)
let text (node : #Dom.node Js.t) value =
  node##.textContent := Js.some (Js.string value)

let add_text parent tag value =
  let child = element tag in
  text child value;
  Dom.appendChild parent child;
  child

let attribute node name value =
  node##setAttribute (Js.string name) (Js.string value)

let option select value label =
  let item = Dom_html.createOption document in
  item##.value := Js.string value;
  text item label;
  Dom.appendChild select item

let button parent caption action =
  let node = Dom_html.createButton document in
  node##._type := Js.string "button";
  text node caption;
  node##.onclick := Dom_html.handler (fun _ -> action (); Js._false);
  Dom.appendChild parent node

let labelled parent caption control =
  let label = element "label" in
  ignore (add_text label "span" caption);
  Dom.appendChild label control;
  Dom.appendChild parent label

let effective entry =
  Int64.add (Int64.of_int entry.departure.scheduled_minute)
    (Int64.of_int entry.delay)

let format_time minute =
  let day_length = 1440L in
  let quotient = Int64.div minute day_length in
  let remainder = Int64.rem minute day_length in
  let day, within_day =
    if Int64.compare remainder 0L < 0 then
      Int64.pred quotient, Int64.add remainder day_length
    else quotient, remainder
  in
  let hours = Int64.to_int (Int64.div within_day 60L) in
  let minutes = Int64.to_int (Int64.rem within_day 60L) in
  Printf.sprintf "Giorno %s · %02d:%02d" (Int64.to_string day) hours minutes

let parse_delay raw =
  let value = String.trim raw in
  let rec digits index =
    index = String.length value
    || (value.[index] >= '0' && value.[index] <= '9' && digits (index + 1))
  in
  let first = if String.length value > 0 && value.[0] = '+' then 1 else 0 in
  if String.length value = first || not (digits first) then None
  else
    match int_of_string_opt value with
    | Some number when number >= 0 -> Some number
    | _ -> None

let mount root ~now departures =
  List.iter
    (fun departure ->
      if departure.initial_delay < 0 then
        invalid_arg "Departure_board.mount: ritardo iniziale negativo")
    departures;
  let entries =
    Array.of_list
      (List.map (fun departure -> { departure; delay = departure.initial_delay }) departures)
  in
  let lines =
    departures
    |> List.map (fun departure -> departure.line)
    |> List.sort_uniq String.compare
    |> Array.of_list
  in
  let current = ref (Int64.of_int now) in
  let selected_line = ref None in
  let only_thirty = ref false in
  text root "";
  attribute root "class" "departure-board";
  ignore (add_text root "h1" "Prossime partenze");
  let clock = add_text root "p" "" in
  attribute clock "class" "clock";
  attribute clock "aria-live" "polite";
  let filters = element "div" in
  attribute filters "class" "controls";
  Dom.appendChild root filters;
  let line_select = Dom_html.createSelect document in
  option line_select "-1" "Tutte le linee";
  Array.iteri
    (fun index line -> option line_select (string_of_int index) line)
    lines;
  line_select##.value := Js.string "-1";
  labelled filters "Linea " line_select;
  let thirty = Dom_html.createInput document in
  thirty##._type := Js.string "checkbox";
  labelled filters "Solo entro 30 minuti " thirty;
  let table = element "table" in
  ignore (add_text table "caption" "Partenze ordinate per orario effettivo");
  let head = element "thead" in
  let heading = element "tr" in
  List.iter
    (fun caption ->
      let cell = add_text heading "th" caption in
      attribute cell "scope" "col")
    ["ID"; "Linea"; "Destinazione"; "Banchina"; "Orario effettivo"; "Attesa"; "Ritardo"];
  Dom.appendChild head heading;
  Dom.appendChild table head;
  let body = element "tbody" in
  Dom.appendChild table body;
  Dom.appendChild root table;
  let empty = add_text root "p" "" in
  attribute empty "role" "status";
  let panel = element "section" in
  ignore (add_text panel "h2" "Controllo partenze");
  ignore (add_text panel "p" "Il nuovo ritardo sostituisce quello precedente. Sono disponibili anche le partenze nascoste o trascorse.");
  let panel_controls = element "div" in
  attribute panel_controls "class" "controls";
  Dom.appendChild panel panel_controls;
  let departure_select = Dom_html.createSelect document in
  Array.iteri
    (fun index entry ->
      let departure = entry.departure in
      option departure_select (string_of_int index)
        (Printf.sprintf "%s · %s · %s" departure.id departure.line departure.destination))
    entries;
  labelled panel_controls "Partenza " departure_select;
  let delay_input = Dom_html.createInput document in
  delay_input##._type := Js.string "text";
  attribute delay_input "inputmode" "numeric";
  labelled panel_controls "Ritardo (minuti) " delay_input;
  let message = add_text panel "p" "" in
  attribute message "role" "status";
  attribute message "aria-live" "polite";
  let render () =
    text clock ("Ora simulata: " ^ format_time !current);
    text body "";
    let visible =
      Array.to_list entries
      |> List.filter (fun entry ->
          let wait = Int64.sub (effective entry) !current in
          Int64.compare wait 0L >= 0
          && (not !only_thirty || Int64.compare wait 30L <= 0)
          && (match !selected_line with
              | None -> true
              | Some line -> entry.departure.line = line))
      |> List.stable_sort (fun left right ->
          let order = Int64.compare (effective left) (effective right) in
          if order <> 0 then order
          else String.compare left.departure.id right.departure.id)
    in
    List.iter
      (fun entry ->
        let departure = entry.departure in
        let row = element "tr" in
        let wait = Int64.sub (effective entry) !current in
        List.iter (fun value -> ignore (add_text row "td" value))
          [departure.id; departure.line; departure.destination; departure.platform;
           format_time (effective entry); Int64.to_string wait ^ " min";
           string_of_int entry.delay ^ " min"];
        Dom.appendChild body row)
      visible;
    text empty (if visible = [] then "Nessuna partenza corrisponde ai filtri." else "")
  in
  let selected_entry () =
    match int_of_string_opt (Js.to_string departure_select##.value) with
    | Some index when index >= 0 && index < Array.length entries -> Some entries.(index)
    | _ -> None
  in
  let load_delay () =
    text message "";
    match selected_entry () with
    | Some entry -> delay_input##.value := Js.string (string_of_int entry.delay)
    | None -> delay_input##.value := Js.string ""
  in
  departure_select##.onchange := Dom_html.handler (fun _ -> load_delay (); Js._false);
  line_select##.onchange := Dom_html.handler (fun _ ->
    selected_line :=
      (match int_of_string_opt (Js.to_string line_select##.value) with
       | Some index when index >= 0 && index < Array.length lines -> Some lines.(index)
       | _ -> None);
    render ();
    Js._false);
  thirty##.onchange := Dom_html.handler (fun _ ->
    only_thirty := Js.to_bool thirty##.checked;
    render ();
    Js._false);
  button filters "Avanza di un minuto" (fun () ->
    current := Int64.succ !current;
    render ());
  button panel_controls "Applica ritardo" (fun () ->
    match selected_entry () with
    | None -> text message "Nessuna partenza disponibile."
    | Some entry ->
        match parse_delay (Js.to_string delay_input##.value) with
        | None ->
            text message "Inserisci un intero non negativo rappresentabile come int OCaml."
        | Some delay ->
            entry.delay <- delay;
            render ();
            text message (Printf.sprintf "Ritardo di %s aggiornato a %d minuti." entry.departure.id delay));
  Dom.appendChild root panel;
  let unavailable = Array.length entries = 0 in
  departure_select##.disabled := Js.bool unavailable;
  delay_input##.disabled := Js.bool unavailable;
  load_delay ();
  render ()

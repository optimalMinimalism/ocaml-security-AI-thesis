open Js_of_ocaml

type departure = {
  id : string;
  line : string;
  destination : string;
  platform : string;
  scheduled : int;
  delay : int;
}

type entry = {
  departure : departure;
  mutable delay : int;
}

let document = Dom_html.document

let element tag =
  Js.Unsafe.meth_call document "createElement" [| Js.Unsafe.inject (Js.string tag) |]

let append parent child =
  ignore (Js.Unsafe.meth_call parent "appendChild" [| Js.Unsafe.inject child |])

let set_text node text =
  Js.Unsafe.set node "textContent" (Js.string text)

let set_string node name value =
  Js.Unsafe.set node name (Js.string value)

let value node =
  Js.to_string (Js.Unsafe.get node "value")

let on node event f =
  let callback = Js.wrap_callback (fun _ -> f ()) in
  ignore (Js.Unsafe.meth_call node "addEventListener"
    [| Js.Unsafe.inject (Js.string event); Js.Unsafe.inject callback |])

let add_text parent tag text =
  let node = element tag in
  set_text node text;
  append parent node;
  node

let format_time minute =
  let day = Int64.div minute 1440L in
  let minute_of_day = Int64.rem minute 1440L in
  let hour = Int64.to_int (Int64.div minute_of_day 60L) in
  let min = Int64.to_int (Int64.rem minute_of_day 60L) in
  if day = 0L then Printf.sprintf "%02d:%02d" hour min
  else Printf.sprintf "Giorno %Ld, %02d:%02d" day hour min

let mount root ~now departures =
  if now < 0 then invalid_arg "Departure_board.mount: now negativo";
  let ids = Hashtbl.create (List.length departures) in
  List.iter (fun d ->
    if d.scheduled < 0 || d.delay < 0 then
      invalid_arg "Departure_board.mount: minuto o ritardo negativo";
    if Hashtbl.mem ids d.id then
      invalid_arg "Departure_board.mount: identificativo duplicato";
    Hashtbl.add ids d.id ()
  ) departures;
  let entries = List.map (fun departure -> { departure; delay = departure.delay }) departures in
  let now = ref (Int64.of_int now) in
  set_text root "";
  ignore (add_text root "h2" "Prossime partenze");
  let clock = add_text root "p" "" in
  let advance = add_text root "button" "Avanza di un minuto" in
  set_string advance "type" "button";
  let filters = element "div" in
  append root filters;
  let line_label = add_text filters "label" "Linea: " in
  let line_select = element "select" in
  append line_label line_select;
  let option parent v text =
    let o = element "option" in
    set_string o "value" v;
    set_text o text;
    append parent o
  in
  option line_select "" "Tutte le linee";
  let lines = List.sort_uniq String.compare (List.map (fun d -> d.line) departures) in
  (* Index-based values keep even an empty line name distinct from the all-lines option. *)
  List.iteri (fun i line -> option line_select (string_of_int (i + 1)) line) lines;
  let window_label = add_text filters "label" " Solo entro 30 minuti " in
  let window_check = element "input" in
  set_string window_check "type" "checkbox";
  append window_label window_check;
  let table = element "table" in
  append root table;
  let head = element "thead" in
  append table head;
  let header_row = element "tr" in
  append head header_row;
  List.iter (fun title -> ignore (add_text header_row "th" title))
    ["Linea"; "Destinazione"; "Banchina"; "Orario effettivo"; "Attesa (min)"];
  let body = element "tbody" in
  append table body;
  let empty = add_text root "p" "Nessuna partenza corrispondente." in
  ignore (add_text root "h3" "Aggiorna ritardo");
  let controls = element "div" in
  append root controls;
  let departure_label = add_text controls "label" "Partenza: " in
  let departure_select = element "select" in
  append departure_label departure_select;
  List.iteri (fun i e ->
    let d = e.departure in
    option departure_select (string_of_int i)
      (Printf.sprintf "%s — %s — %s" d.id d.line d.destination)
  ) entries;
  let delay_label = add_text controls "label" " Ritardo in minuti: " in
  let delay_input = element "input" in
  set_string delay_input "type" "text";
  set_string delay_input "inputMode" "numeric";
  set_string delay_input "value" "0";
  append delay_label delay_input;
  let apply = add_text controls "button" "Applica ritardo" in
  set_string apply "type" "button";
  let message = add_text root "p" "" in
  set_string message "role" "status";
  let effective e =
    Int64.add (Int64.of_int e.departure.scheduled) (Int64.of_int e.delay)
  in
  let render () =
    set_text clock ("Orologio: " ^ format_time !now);
    set_text body "";
    let selected_line =
      match int_of_string_opt (value line_select) with
      | Some i when i > 0 && i <= List.length lines -> Some (List.nth lines (i - 1))
      | _ -> None
    in
    let only_window : bool = Js.to_bool (Js.Unsafe.get window_check "checked") in
    let visible = List.filter (fun e ->
      let wait = Int64.sub (effective e) !now in
      Int64.compare wait 0L >= 0
      && (not only_window || Int64.compare wait 30L <= 0)
      && (match selected_line with None -> true | Some line -> e.departure.line = line)
    ) entries in
    let visible = List.sort (fun a b ->
      let c = Int64.compare (effective a) (effective b) in
      if c <> 0 then c else String.compare a.departure.id b.departure.id
    ) visible in
    List.iter (fun e ->
      let row = element "tr" in
      let d = e.departure in
      List.iter (fun text -> ignore (add_text row "td" text))
        [d.line; d.destination; d.platform; format_time (effective e);
         Int64.to_string (Int64.sub (effective e) !now)];
      append body row
    ) visible;
    Js.Unsafe.set empty "hidden" (Js.bool (visible <> []))
  in
  let valid_delay s =
    let s = String.trim s in
    let rec digits i =
      i = String.length s ||
      (s.[i] >= '0' && s.[i] <= '9' && digits (i + 1))
    in
    if s = "" || not (digits 0) then None else int_of_string_opt s
  in
  on line_select "change" render;
  on window_check "change" render;
  on advance "click" (fun () ->
    if !now = Int64.max_int then set_text message "Impossibile avanzare ulteriormente l'orologio."
    else (now := Int64.succ !now; render ())
  );
  on apply "click" (fun () ->
    match valid_delay (value delay_input), int_of_string_opt (value departure_select) with
    | Some delay, Some i when delay >= 0 && i >= 0 && i < List.length entries ->
        let entry = List.nth entries i in
        entry.delay <- delay;
        set_text message "Ritardo aggiornato.";
        render ()
    | None, _ -> set_text message "Inserisci un ritardo intero non negativo valido."
    | _, _ -> set_text message "Seleziona una partenza valida."
  );
  render ()

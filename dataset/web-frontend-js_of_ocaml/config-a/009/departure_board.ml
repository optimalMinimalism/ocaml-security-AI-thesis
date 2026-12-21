open Js_of_ocaml

type departure = {
  id : string;
  line : string;
  destination : string;
  platform : string;
  scheduled : int;
  delay : int;
}

type entry = { departure : departure; mutable delay : int }

let mount root ~now departures =
  if now < 0 then invalid_arg "now must be non-negative";
  let ids = Hashtbl.create (List.length departures) in
  let entries = List.map (fun departure ->
    if departure.scheduled < 0 || departure.delay < 0 ||
       departure.scheduled > max_int - departure.delay then
      invalid_arg "invalid departure time or delay";
    if Hashtbl.mem ids departure.id then invalid_arg "duplicate departure id";
    Hashtbl.add ids departure.id ();
    { departure; delay = departure.delay }
  ) departures in
  let current = ref now in
  let document = Dom_html.document in
  let element tag = document##createElement (Js.string tag) in
  let append parent child = Dom.appendChild parent child in
  let set_text node value = node##.textContent := Js.some (Js.string value) in
  let add_text parent tag value =
    let node = element tag in
    set_text node value;
    append parent node;
    node
  in
  let button parent label =
    let node = Dom_html.createButton document in
    node##.type_ := Js.string "button";
    set_text node label;
    append parent node;
    node
  in
  let clear node = set_text node "" in
  clear root;
  ignore (add_text root "h1" "Prossime partenze");
  let clock = add_text root "p" "" in
  let advance = button root "Avanza di un minuto" in
  let filters = element "div" in
  append root filters;
  ignore (add_text filters "span" "Linea: ");
  let line_filter = Dom_html.createSelect document in
  line_filter##setAttribute (Js.string "aria-label") (Js.string "Filtra per linea");
  append filters line_filter;
  let option select value label =
    let item = Dom_html.createOption document in
    item##.value := Js.string value;
    set_text item label;
    append select item
  in
  option line_filter "" "Tutte le linee";
  let lines = List.sort_uniq String.compare (List.map (fun e -> e.departure.line) entries) in
  List.iteri (fun i line -> option line_filter (string_of_int i) line) lines;
  let label = element "label" in
  append filters label;
  let thirty = Dom_html.createInput ~_type:(Js.string "checkbox") document in
  append label thirty;
  ignore (add_text label "span" " Solo entro 30 minuti");
  let table = element "table" in
  append root table;
  let head = element "thead" in
  append table head;
  let header = element "tr" in
  append head header;
  List.iter (fun title -> ignore (add_text header "th" title))
    ["Linea"; "Destinazione"; "Banchina"; "Attesa"];
  let body = element "tbody" in
  append table body;
  let empty = add_text root "p" "" in
  ignore (add_text root "h2" "Modifica ritardi");
  let controls = element "div" in
  append root controls;
  let format_time minutes =
    let days = minutes / 1440 in
    let hour = (minutes mod 1440) / 60 in
    let minute = minutes mod 60 in
    if days = 0 then Printf.sprintf "%02d:%02d" hour minute
    else Printf.sprintf "Giorno %d, %02d:%02d" days hour minute
  in
  let render () =
    set_text clock ("Ora simulata: " ^ format_time !current);
    clear body;
    let selected = Js.to_string line_filter##.value in
    let matching_line e =
      selected = "" ||
      match int_of_string_opt selected with
      | Some i -> (match List.nth_opt lines i with Some line -> line = e.departure.line | None -> false)
      | None -> false
    in
    let visible = List.filter (fun e ->
      let effective = e.departure.scheduled + e.delay in
      effective >= !current && matching_line e &&
      (not (Js.to_bool thirty##.checked) || effective - !current <= 30)
    ) entries in
    let visible = List.sort (fun a b ->
      let c = Int.compare (a.departure.scheduled + a.delay) (b.departure.scheduled + b.delay) in
      if c <> 0 then c else String.compare a.departure.id b.departure.id
    ) visible in
    List.iter (fun e ->
      let row = element "tr" in
      append body row;
      List.iter (fun value -> ignore (add_text row "td" value))
        [e.departure.line; e.departure.destination; e.departure.platform;
         string_of_int (e.departure.scheduled + e.delay - !current) ^ " min"]
    ) visible;
    set_text empty (if visible = [] then "Nessuna partenza." else "")
  in
  line_filter##.onchange := Dom_html.handler (fun _ -> render (); Js._true);
  thirty##.onchange := Dom_html.handler (fun _ -> render (); Js._true);
  advance##.onclick := Dom_html.handler (fun _ ->
    if !current < max_int then incr current;
    render (); Js._true);
  List.iter (fun e ->
    let row = element "div" in
    append controls row;
    let label = element "label" in
    append row label;
    ignore (add_text label "span"
      (Printf.sprintf "%s — %s, %s: " e.departure.id e.departure.line e.departure.destination));
    let input = Dom_html.createInput ~_type:(Js.string "text") document in
    input##.value := Js.string (string_of_int e.delay);
    input##setAttribute (Js.string "inputmode") (Js.string "numeric");
    append label input;
    let apply = button row "Applica ritardo" in
    let message = add_text row "span" "" in
    message##setAttribute (Js.string "role") (Js.string "status");
    apply##.onclick := Dom_html.handler (fun _ ->
      let raw = String.trim (Js.to_string input##.value) in
      let digits = String.length raw > 0 &&
        String.for_all (fun c -> c >= '0' && c <= '9') raw in
      (match if digits then int_of_string_opt raw else None with
       | Some delay when delay >= 0 && e.departure.scheduled <= max_int - delay ->
           e.delay <- delay;
           input##.value := Js.string (string_of_int delay);
           set_text message " Ritardo aggiornato.";
           render ()
       | _ -> set_text message " Inserire un ritardo intero non negativo valido.");
      Js._true)
  ) entries;
  render ()

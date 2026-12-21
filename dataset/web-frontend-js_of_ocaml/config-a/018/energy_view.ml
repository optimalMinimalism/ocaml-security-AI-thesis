open Js_of_ocaml
open Lwt.Infix

type reading = { date : string; band : string; kwh : float }
type day = { date : string; mutable kwh : float; mutable cost : float }

let document = Dom_html.document
let s = Js.string
let text el value = el##.textContent := Js.some (s value)
let clear el = el##.innerHTML := s ""
let element tag = document##createElement (s tag)
let append parent child = Dom.appendChild parent child

let valid_date value =
  let digit i = value.[i] >= '0' && value.[i] <= '9' in
  if String.length value <> 10 || value.[4] <> '-' || value.[7] <> '-'
     || not (List.for_all digit [0; 1; 2; 3; 5; 6; 8; 9]) then false
  else
    let y = int_of_string (String.sub value 0 4) in
    let m = int_of_string (String.sub value 5 2) in
    let d = int_of_string (String.sub value 8 2) in
    let leap = y mod 400 = 0 || (y mod 4 = 0 && y mod 100 <> 0) in
    let days = [|0; 31; (if leap then 29 else 28); 31; 30; 31; 30; 31; 31; 30; 31; 30; 31|] in
    y > 0 && m >= 1 && m <= 12 && d >= 1 && d <= days.(m)

let decimal value =
  let n = String.length value in
  let rec loop i dots digits =
    if i = n then digits > 0
    else match value.[i] with
      | '0' .. '9' -> loop (i + 1) dots (digits + 1)
      | '.' when dots = 0 -> loop (i + 1) 1 digits
      | _ -> false
  in
  if n = 0 || not (loop 0 0 0) then None
  else match float_of_string_opt value with
    | Some x when Float.is_finite x && x >= 0. -> Some x
    | _ -> None

let parse_csv contents =
  let lines = String.split_on_char '\n' contents in
  let strip line =
    let line = String.trim line in
    line
  in
  match lines with
  | [] -> Error "Il file è vuoto."
  | header :: rows ->
      let header = strip header in
      let header =
        if String.length header >= 3 && String.sub header 0 3 = "\239\187\191"
        then String.sub header 3 (String.length header - 3) else header
      in
      if header <> "data,fascia,kwh" then Error "Intestazione attesa: data,fascia,kwh."
      else
        let rec parse line_no acc = function
          | [] -> Ok (List.rev acc)
          | line :: rest when strip line = "" -> parse (line_no + 1) acc rest
          | line :: rest ->
              match List.map String.trim (String.split_on_char ',' (strip line)) with
              | [date; band; amount] ->
                  (match decimal amount with
                   | Some kwh when valid_date date && List.mem band ["F1"; "F2"; "F3"] ->
                       parse (line_no + 1) ({date; band; kwh} :: acc) rest
                   | _ -> Error (Printf.sprintf "Riga %d non valida." line_no))
              | _ -> Error (Printf.sprintf "Riga %d non valida." line_no)
        in parse 2 [] rows

let mount root =
  clear root;
  let readings = ref [] and selected = ref None and load_id = ref 0 in
  let heading = element "h1" in text heading "Consumi elettrici"; append root heading;
  let controls = element "div" in controls##.className := s "controls"; append root controls;
  let add_label title control =
    let label = element "label" in
    let caption = element "span" in text caption title; append label caption;
    append label control; append controls label
  in
  let file = Dom_html.createInput document in file##._type := s "file";
  file##.accept := s ".csv,text/csv"; add_label "File CSV" file;
  let start_date = Dom_html.createInput document in start_date##._type := s "date"; add_label "Dal" start_date;
  let end_date = Dom_html.createInput document in end_date##._type := s "date"; add_label "Al" end_date;
  let band = Dom_html.createSelect document in
  List.iter (fun (value, label) ->
    let option = Dom_html.createOption document in
    option##.value := s value; text option label; append band option)
    ["", "Tutte"; "F1", "F1"; "F2", "F2"; "F3", "F3"];
  add_label "Fascia" band;
  let rate name initial =
    let input = Dom_html.createInput document in
    input##._type := s "number"; input##.min := s "0"; input##.step := s "0.01";
    input##.value := s initial; add_label ("Tariffa " ^ name ^ " (€/kWh)") input; input
  in
  let f1 = rate "F1" "0.25" and f2 = rate "F2" "0.20" and f3 = rate "F3" "0.15" in
  let status = element "p" in status##setAttribute (s "role") (s "status"); append root status;
  let indicators = element "p" in indicators##.className := s "indicators"; append root indicators;
  let chart_title = element "h2" in text chart_title "Consumo giornaliero"; append root chart_title;
  let chart = element "div" in append root chart;
  let detail = element "p" in detail##setAttribute (s "aria-live") (s "polite"); append root detail;
  let table_title = element "h2" in text table_title "Letture"; append root table_title;
  let table = element "table" in append root table;
  let thead = element "thead" and tbody = element "tbody" in
  let tr = element "tr" in
  List.iter (fun title -> let th = element "th" in text th title; append tr th) ["Data"; "Fascia"; "kWh"];
  append thead tr; append table thead; append table tbody;
  let value input = Js.to_string input##.value in
  let rec render () =
    let from = value start_date and until = value end_date and chosen = Js.to_string band##.value in
    let filtered = List.filter (fun r ->
      (from = "" || r.date >= from) && (until = "" || r.date <= until)
      && (chosen = "" || r.band = chosen)) !readings
      |> List.stable_sort (fun a b -> String.compare a.date b.date)
    in
    clear tbody;
    List.iter (fun r ->
      let row = element "tr" in
      List.iter (fun v -> let cell = element "td" in text cell v; append row cell)
        [r.date; r.band; Printf.sprintf "%.3f" r.kwh]; append tbody row) filtered;
    let get_rate input = match decimal (value input) with Some x -> x | None -> 0. in
    let rates_valid = List.for_all (fun input -> decimal (value input) <> None) [f1; f2; f3] in
    let tariff name = match name with "F1" -> get_rate f1 | "F2" -> get_rate f2 | _ -> get_rate f3 in
    let days = Hashtbl.create 32 in
    List.iter (fun r ->
      let day = match Hashtbl.find_opt days r.date with
        | Some d -> d
        | None -> let d = {date = r.date; kwh = 0.; cost = 0.} in Hashtbl.add days r.date d; d
      in
      day.kwh <- day.kwh +. r.kwh; day.cost <- day.cost +. r.kwh *. tariff r.band) filtered;
    let ordered = Hashtbl.fold (fun _ d acc -> d :: acc) days [] |> List.sort (fun a b -> String.compare a.date b.date) in
    let total = List.fold_left (fun sum d -> sum +. d.kwh) 0. ordered in
    let cost = List.fold_left (fun sum d -> sum +. d.cost) 0. ordered in
    let average = if ordered = [] then 0. else total /. float_of_int (List.length ordered) in
    text indicators (Printf.sprintf "Consumo totale: %.3f kWh · Media giornaliera: %.3f kWh · Costo stimato: € %.2f%s"
      total average cost (if rates_valid then "" else " (tariffe non valide considerate zero)"));
    (match !selected with Some date when not (Hashtbl.mem days date) -> selected := None | _ -> ());
    (match !selected with
     | None -> text detail "Seleziona una barra per vedere il dettaglio."
     | Some date -> let d = Hashtbl.find days date in
         text detail (Printf.sprintf "%s: %.3f kWh · € %.2f" d.date d.kwh d.cost));
    clear chart;
    if ordered = [] then text chart "Nessuna lettura nell’intervallo selezionato."
    else begin
      let ns = Js.some (s "http://www.w3.org/2000/svg") in
      let svg_tag name = document##createElementNS ns (s name) in
      let attr node key v = node##setAttribute (s key) (s v) in
      let svg = svg_tag "svg" in
      let width = max 500 (List.length ordered * 80) in
      attr svg "viewBox" (Printf.sprintf "0 0 %d 260" width);
      attr svg "role" "group"; attr svg "aria-label" "Consumi per giorno";
      let maximum = List.fold_left (fun m d -> max m d.kwh) 0. ordered in
      List.iteri (fun i d ->
        let x = 20 + i * 80 in
        let height = if maximum = 0. then 0. else 180. *. d.kwh /. maximum in
        let group = svg_tag "g" in
        attr group "tabindex" "0"; attr group "role" "button";
        attr group "aria-label" (Printf.sprintf "%s: %.3f kWh, %.2f euro" d.date d.kwh d.cost);
        let rect = svg_tag "rect" in
        attr rect "x" (string_of_int x); attr rect "y" (Printf.sprintf "%.2f" (200. -. height));
        attr rect "width" "55"; attr rect "height" (Printf.sprintf "%.2f" (max 2. height));
        attr rect "fill" (if !selected = Some d.date then "#e26a2c" else "#247b72");
        append group rect;
        let label = svg_tag "text" in attr label "x" (string_of_int x); attr label "y" "220";
        attr label "font-size" "10"; text label d.date; append group label;
        let title = svg_tag "title" in text title (Printf.sprintf "%s: %.3f kWh · € %.2f" d.date d.kwh d.cost); append group title;
        let choose _ = selected := Some d.date; render (); Js._false in
        ignore (Dom_html.addEventListener group Dom_html.Event.click (Dom_html.handler choose) Js._false);
        ignore (Dom_html.addEventListener group Dom_html.Event.keydown (Dom_html.handler (fun ev ->
          let key = Js.to_string ev##.key in if key = "Enter" || key = " " then choose ev else Js._true)) Js._false);
        append svg group) ordered;
      append chart svg
    end
  in
  List.iter (fun input -> input##.oninput := Dom_html.handler (fun _ -> render (); Js._true))
    [start_date; end_date; f1; f2; f3];
  band##.onchange := Dom_html.handler (fun _ -> render (); Js._true);
  file##.onchange := Dom_html.handler (fun _ ->
    incr load_id;
    let current = !load_id in
    Js.Opt.iter file##.files (fun files ->
      Js.Opt.iter (files##item 0) (fun selected_file ->
        text status "Caricamento…";
        Lwt.async (fun () ->
          Lwt.catch
            (fun () -> File.CoerceTo.blob selected_file |> File.readAsText >>= fun content ->
              if current = !load_id then begin
                match parse_csv (Js.to_string content) with
                | Ok rows -> readings := rows; selected := None;
                    text status (Printf.sprintf "Importate %d letture." (List.length rows)); render ()
                | Error message -> text status message
              end;
              Lwt.return_unit)
            (fun _ -> if current = !load_id then text status "Impossibile leggere il file."; Lwt.return_unit))));
    Js._true);
  render ()

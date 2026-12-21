open Js_of_ocaml
open Lwt.Infix

module U = Js.Unsafe

type reading = { date : string; band : string; kwh : float }
type day = { date : string; mutable kwh : float; mutable cost : float }

let document = Dom_html.document
let inject_string s = U.inject (Js.string s)
let get_string o name = Js.to_string (U.coerce (U.get o name))
let set_string o name value = U.set o name (Js.string value)
let call o name args = U.meth_call o name args
let element tag = U.meth_call document "createElement" [| inject_string tag |]
let svg_element tag =
  U.meth_call document "createElementNS"
    [| inject_string "http://www.w3.org/2000/svg"; inject_string tag |]
let attr node name value =
  ignore (call node "setAttribute" [| inject_string name; inject_string value |])
let append parent child = ignore (call parent "appendChild" [| U.inject child |])
let text node value = set_string node "textContent" value
let clear node = set_string node "textContent" ""
let listen node event f =
  ignore (call node "addEventListener"
    [| inject_string event; U.inject (Js.wrap_callback (fun _ -> f ())) |])
let make parent tag content =
  let node = element tag in
  text node content; append parent node; node
let input parent kind value =
  let node = element "input" in
  attr node "type" kind; set_string node "value" value; append parent node; node
let label parent title = make parent "label" title
let option parent value title =
  let node = make parent "option" title in attr node "value" value
let fmt x = Printf.sprintf "%.2f" x
let finite x = match classify_float x with FP_nan | FP_infinite -> false | _ -> true

let valid_date s =
  let digits a b =
    let rec loop i = i > b || (s.[i] >= '0' && s.[i] <= '9' && loop (i + 1)) in
    loop a
  in
  if String.length s <> 10 || s.[4] <> '-' || s.[7] <> '-'
     || not (digits 0 3 && digits 5 6 && digits 8 9) then false
  else
    let y = int_of_string (String.sub s 0  4)
    and m = int_of_string (String.sub s 5 2)
    and d = int_of_string (String.sub s 8 2) in
    let leap = y mod 400 = 0 || (y mod 4 = 0 && y mod 100 <> 0) in
    let days = [| 31; (if leap then 29 else 28); 31; 30; 31; 30; 31; 31; 30; 31; 30; 31 |] in
    y >= 1 && m >= 1 && m <= 12 && d >= 1 && d <= days.(m - 1)

let decimal s =
  let n = String.length s in
  let rec scan i digits dot =
    if i = n then digits
    else match s.[i] with
      | '0'..'9' -> scan (i + 1) true dot
      | '.' when not dot -> scan (i + 1) digits true
      | _ -> false
  in
  n > 0 && scan 0 false false

let parse_csv contents =
  let contents =
    if String.length contents >= 3 && String.sub contents 0 3 = "\xef\xbb\xbf"
    then String.sub contents 3 (String.length contents - 3) else contents
  in
  let lines = String.split_on_char '\n' contents in
  let clean s =
    let n = String.length s in
    if n > 0 && s.[n - 1] = '\r' then String.sub s 0 (n - 1) else s
  in
  match lines with
  | [] -> Error "File vuoto."
  | header :: rest when clean header <> "data,fascia,kwh" ->
      Error "Intestazione attesa: data,fascia,kwh."
  | _ :: rest ->
      let rec loop number acc = function
        | [] -> Ok (List.rev acc)
        | [line] when clean line = "" -> Ok (List.rev acc)
        | line :: tail ->
            let line = clean line in
            (match String.split_on_char ',' line with
             | [date; band; amount] when valid_date date &&
                 (band = "F1" || band = "F2" || band = "F3") && decimal amount ->
                 (match float_of_string_opt amount with
                  | Some kwh when finite kwh && kwh >= 0. ->
                      loop (number + 1) ({ date; band; kwh } :: acc) tail
                  | _ -> Error (Printf.sprintf "Consumo non valido alla riga %d." number))
             | _ -> Error (Printf.sprintf "Riga %d non valida." number))
      in loop 2 [] rest

let read_file file =
  let promise, wake = Lwt.wait () in
  let reader = U.new_obj (U.variable "FileReader") [||] in
  U.set reader "onload" (Js.wrap_callback (fun _ ->
    let result = get_string reader "result" in
    Lwt.wakeup_later wake (Ok result)));
  U.set reader "onerror" (Js.wrap_callback (fun _ ->
    Lwt.wakeup_later wake (Error "Impossibile leggere il file.")));
  ignore (call reader "readAsText" [| U.inject file; inject_string "UTF-8" |]);
  promise

let mount root =
  clear root;
  let root = U.coerce root in
  ignore (make root "h1" "Consumi elettrici");
  let controls = make root "div" "" in attr controls "class" "controls";
  let file_label = label controls "File CSV " in
  let file_input = input file_label "file" "" in attr file_input "accept" ".csv,text/csv";
  let from_label = label controls "Dal " in let from_input = input from_label "date" "" in
  let to_label = label controls "Al " in let to_input = input to_label "date" "" in
  let band_label = label controls "Fascia " in
  let band_input = element "select" in append band_label band_input;
  List.iter (fun (v, t) -> option band_input v t)
    ["Tutte", "Tutte"; "F1", "F1"; "F2", "F2"; "F3", "F3"];
  let rates = List.map (fun band ->
    let l = label controls ("Tariffa " ^ band ^ " (€/kWh) ") in
    let i = input l "number" "0.20" in
    attr i "min" "0"; attr i "step" "0.01"; (band, i)) ["F1"; "F2"; "F3"] in
  let status = make root "p" "Seleziona un file CSV." in attr status "role" "status";
  let metrics = make root "p" "" in attr metrics "class" "metrics";
  let chart = make root "div" "" in
  let detail = make root "p" "" in attr detail "aria-live" "polite";
  ignore (make root "h2" "Letture filtrate");
  let table = element "table" in append root table;
  let thead = element "thead" in append table thead;
  let header = element "tr" in append thead header;
  List.iter (fun title -> ignore (make header "th" title)) ["Data"; "Fascia"; "kWh"];
  let tbody = element "tbody" in append table tbody;
  let readings = ref [] and selected = ref None and generation = ref 0 in
  let rate band =
    let v = get_string (List.assoc band rates) "value" in
    match float_of_string_opt v with Some x when finite x && x >= 0. -> x | _ -> 0.
  in
  let render () =
    let first = get_string from_input "value" and last = get_string to_input "value"
    and band = get_string band_input "value" in
    let filtered = List.filter (fun r ->
      (first = "" || r.date >= first) && (last = "" || r.date <= last) &&
      (band = "Tutte" || r.band = band)) !readings in
    clear tbody;
    List.iter (fun r ->
      let row = element "tr" in append tbody row;
      List.iter (fun value -> ignore (make row "td" value)) [r.date; r.band; fmt r.kwh]) filtered;
    let by_date = Hashtbl.create 32 in
    List.iter (fun r ->
      let d = match Hashtbl.find_opt by_date r.date with
        | Some d -> d
        | None -> let d = { date = r.date; kwh = 0.; cost = 0. } in
            Hashtbl.add by_date r.date d; d in
      d.kwh <- d.kwh +. r.kwh;
      d.cost <- d.cost +. r.kwh *. rate r.band) filtered;
    let days = Hashtbl.fold (fun _ d acc -> d :: acc) by_date []
      |> List.sort (fun a b -> String.compare a.date b.date) in
    let total, cost = List.fold_left (fun (k, c) d -> (k +. d.kwh, c +. d.cost)) (0., 0.) days in
    let average = if days = [] then 0. else total /. float_of_int (List.length days) in
    text metrics (Printf.sprintf "Consumo totale: %s kWh · Media giornaliera: %s kWh · Costo stimato: € %s"
      (fmt total) (fmt average) (fmt cost));
    (match !selected with Some date when not (Hashtbl.mem by_date date) -> selected := None | _ -> ());
    clear detail;
    (match !selected with
     | Some date -> let d = Hashtbl.find by_date date in
         text detail (Printf.sprintf "%s: %s kWh · costo € %s" d.date (fmt d.kwh) (fmt d.cost))
     | None -> ());
    clear chart;
    if days = [] then ignore (make chart "p" "Nessuna lettura nel filtro.")
    else begin
      let width = max 600 (List.length days * 70) and height = 260 in
      let svg = svg_element "svg" in
      attr svg "viewBox" (Printf.sprintf "0 0 %d %d" width height);
      attr svg "width" (string_of_int width); attr svg "height" (string_of_int height);
      attr svg "role" "group"; attr svg "aria-label" "Consumo giornaliero: seleziona una barra per il dettaglio";
      append chart svg;
      let max_kwh = List.fold_left (fun m d -> max m d.kwh) 0. days in
      let step = float_of_int width /. float_of_int (List.length days) in
      List.iteri (fun i d ->
        let x = float_of_int i *. step +. step *. 0.15 in
        let bar_height = if max_kwh = 0. then 2. else max 2. (d.kwh /. max_kwh *. 190.) in
        let rect = svg_element "rect" in
        attr rect "x" (string_of_float x); attr rect "y" (string_of_float (210. -. bar_height));
        attr rect "width" (string_of_float (step *. 0.7)); attr rect "height" (string_of_float bar_height);
        attr rect "fill" (if !selected = Some d.date then "#164e83" else "#3984bf");
        attr rect "tabindex" "0"; attr rect "role" "button";
        attr rect "aria-label" (Printf.sprintf "%s: %s kWh, € %s" d.date (fmt d.kwh) (fmt d.cost));
        let title = svg_element "title" in text title (Printf.sprintf "%s: %s kWh" d.date (fmt d.kwh)); append rect title;
        let choose () = selected := Some d.date; render () in
        listen rect "click" choose;
        ignore (call rect "addEventListener" [| inject_string "keydown";
          U.inject (Js.wrap_callback (fun event ->
            let key = get_string event "key" in
            if key = "Enter" || key = " " then (ignore (call event "preventDefault" [||]); choose ()))) |]);
        append svg rect;
        let caption = svg_element "text" in
        attr caption "x" (string_of_float (float_of_int i *. step +. step /. 2.));
        attr caption "y" "230"; attr caption "text-anchor" "middle"; attr caption "font-size" "10";
        text caption d.date; append svg caption) days
    end
  in
  List.iter (fun node -> listen node "input" render; listen node "change" render)
    (from_input :: to_input :: band_input :: List.map snd rates);
  listen file_input "change" (fun () ->
    incr generation;
    let this_generation = !generation in
    let files = U.get file_input "files" in
    let length : int = U.get files "length" in
    if length > 0 then begin
      let file = call files "item" [| U.inject 0 |] in
      text status "Lettura del file…";
      Lwt.async (fun () ->
        Lwt.catch
          (fun () -> read_file file >|= fun result ->
            if this_generation = !generation then
              match result with
              | Error message -> text status message
              | Ok contents ->
                  (match parse_csv contents with
                   | Error message -> text status message
                   | Ok rows ->
                       readings := List.stable_sort (fun a b -> String.compare a.date b.date) rows;
                       selected := None;
                       text status (Printf.sprintf "Importate %d letture." (List.length rows));
                       render ()))
          (fun _ -> if this_generation = !generation then text status "Errore durante la lettura del file."; Lwt.return_unit))
    end);
  render ()

open Js_of_ocaml

type date = { year : int; month : int; day : int }

type plant = {
  id : int;
  name : string;
  room : string;
  interval_days : int;
  last_watered : date;
}

let leap year =
  year mod 4 = 0 && (year mod 100 <> 0 || year mod 400 = 0)

let days_in_month year = function
  | 1 | 3 | 5 | 7 | 8 | 10 | 12 -> 31
  | 4 | 6 | 9 | 11 -> 30
  | 2 -> if leap year then 29 else 28
  | _ -> 0

let validate_date d =
  if d.year < 1 || d.year > 9999 || d.month < 1 || d.month > 12
     || d.day < 1 || d.day > days_in_month d.year d.month
  then invalid_arg "Data non valida"

let date_of_string s =
  let digit i =
    let c = s.[i] in
    if c < '0' || c > '9' then invalid_arg "Data non valida";
    Char.code c - Char.code '0'
  in
  if String.length s <> 10 || s.[4] <> '-' || s.[7] <> '-' then
    invalid_arg "La data deve essere nel formato YYYY-MM-DD";
  let d = {
    year = digit 0 * 1000 + digit 1 * 100 + digit 2 * 10 + digit 3;
    month = digit 5 * 10 + digit 6;
    day = digit 8 * 10 + digit 9;
  } in
  validate_date d;
  d

(* Numero di giorni trascorsi dal 1 gennaio dell'anno 1. *)
let ordinal d =
  validate_date d;
  let y = d.year - 1 in
  let result = ref (365 * y + y / 4 - y / 100 + y / 400) in
  for m = 1 to d.month - 1 do
    result := !result + days_in_month d.year m
  done;
  !result + d.day - 1

let mount root ~today plants =
  let today_day = ordinal today in
  let ids = Hashtbl.create (List.length plants) in
  List.iter (fun p ->
    let last = ordinal p.last_watered in
    if p.interval_days <= 0 || p.interval_days > max_int - last then
      invalid_arg "Intervallo di annaffiatura non valido";
    if Hashtbl.mem ids p.id then invalid_arg "Identificativo duplicato";
    Hashtbl.add ids p.id ()
  ) plants;
  (* Assicura che anche una nuova registrazione non causi overflow. *)
  List.iter (fun p ->
    if p.interval_days > max_int - today_day then
      invalid_arg "Intervallo di annaffiatura non valido"
  ) plants;
  let current = ref plants in
  let undo = ref None in
  let room_filter = ref None in
  let status_filter = ref "all" in
  let document = Dom_html.document in
  let element tag = Dom_html.createElement document (Js.string tag) in
  let text el value = el##.textContent := Js.some (Js.string value) in
  let append parent child = Dom.appendChild parent child in
  let set_attr el name value = el##setAttribute (Js.string name) (Js.string value) in
  let listen el event f =
    ignore (Dom_html.addEventListener el event
      (Dom_html.handler (fun _ -> f (); Js._false)) Js._false)
  in
  let due p = ordinal p.last_watered + p.interval_days in
  let rec render () =
    root##.innerHTML := Js.string "";
    let heading = element "h2" in
    text heading "Annaffiature";
    append root heading;

    let controls = element "div" in
    let room_label = element "label" in
    text room_label "Stanza: ";
    let room_select = Dom_html.createSelect document in
    let room_option value label selected =
      let option = Dom_html.createOption document in
      option##.value := Js.string value;
      option##.textContent := Js.some (Js.string label);
      option##.selected := Js.bool selected;
      append room_select option
    in
    room_option "" "Tutte le stanze" (!room_filter = None);
    let rooms = List.sort_uniq String.compare (List.map (fun p -> p.room) !current) in
    List.iteri (fun i room ->
      room_option (string_of_int i) room (!room_filter = Some room)
    ) rooms;
    listen room_select Dom_html.Event.change (fun () ->
      let value = Js.to_string room_select##.value in
      room_filter := (if value = "" then None else List.nth_opt rooms (int_of_string value));
      render ());
    append room_label room_select;
    append controls room_label;

    let status_label = element "label" in
    text status_label " Stato: ";
    let status_select = Dom_html.createSelect document in
    List.iter (fun (value, label) ->
      let option = Dom_html.createOption document in
      option##.value := Js.string value;
      option##.textContent := Js.some (Js.string label);
      option##.selected := Js.bool (!status_filter = value);
      append status_select option
    ) ["all", "Tutte"; "today", "Da annaffiare oggi"; "overdue", "In ritardo"];
    listen status_select Dom_html.Event.change (fun () ->
      status_filter := Js.to_string status_select##.value;
      render ());
    append status_label status_select;
    append controls status_label;
    append root controls;

    let undo_button = Dom_html.createButton document in
    undo_button##.type_ := Js.string "button";
    text undo_button "Annulla ultima annaffiatura";
    undo_button##.disabled := Js.bool (!undo = None);
    listen undo_button Dom_html.Event.click (fun () ->
      (match !undo with
       | None -> ()
       | Some (id, previous) ->
           current := List.map (fun p ->
             if p.id = id then { p with last_watered = previous } else p
           ) !current;
           undo := None);
      render ());
    append root undo_button;

    let visible =
      List.filter (fun p ->
        (match !room_filter with None -> true | Some room -> p.room = room)
        && (match !status_filter with
            | "today" -> due p = today_day
            | "overdue" -> due p < today_day
            | _ -> true)
      ) !current
      |> List.sort (fun a b ->
        let c = compare (due a) (due b) in
        if c <> 0 then c else
        let c = String.compare a.name b.name in
        if c <> 0 then c else compare a.id b.id)
    in
    if visible = [] then (
      let empty = element "p" in
      text empty "Nessuna pianta corrisponde ai filtri.";
      append root empty
    );
    let list = element "ul" in
    List.iter (fun p ->
      let item = element "li" in
      let difference = due p - today_day in
      let status =
        if difference = 0 then "da annaffiare oggi"
        else if difference < 0 then
          Printf.sprintf "in ritardo di %d giorni" (-difference)
        else Printf.sprintf "tra %d giorni" difference
      in
      let description = element "span" in
      text description (Printf.sprintf "%s — %s — %s " p.name p.room status);
      append item description;
      let button = Dom_html.createButton document in
      button##.type_ := Js.string "button";
      text button "Registra annaffiatura";
      set_attr button "aria-label" ("Registra annaffiatura per " ^ p.name);
      listen button Dom_html.Event.click (fun () ->
        undo := Some (p.id, p.last_watered);
        current := List.map (fun plant ->
          if plant.id = p.id then { plant with last_watered = today } else plant
        ) !current;
        render ());
      append item button;
      append list item
    ) visible;
    append root list
  in
  render ()

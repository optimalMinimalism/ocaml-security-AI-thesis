open Js_of_ocaml

type date = { year : int; month : int; day : int }

type plant = {
  id : int;
  name : string;
  room : string;
  interval_days : int;
  last_watered : date;
}

let leap y = y mod 4 = 0 && (y mod 100 <> 0 || y mod 400 = 0)

let valid_date d =
  let days = [|31; (if leap d.year then 29 else 28); 31; 30; 31; 30; 31; 31; 30; 31; 30; 31|] in
  d.year >= 1 && d.year <= 9999 && d.month >= 1 && d.month <= 12
  && d.day >= 1 && d.day <= days.(d.month - 1)

(* Gregorian calendar day number; only differences are used. *)
let day_number d =
  let y = if d.month <= 2 then d.year - 1 else d.year in
  let era = y / 400 in
  let yoe = y - era * 400 in
  let m = d.month + (if d.month > 2 then -3 else 9) in
  let doy = (153 * m + 2) / 5 + d.day - 1 in
  era * 146097 + yoe * 365 + yoe / 4 - yoe / 100 + doy

let text s = Dom_html.document##createTextNode (Js.string s)
let append parent child = Dom.appendChild parent child

let mount root ~today plants =
  if not (valid_date today) then invalid_arg "Data corrente non valida";
  let ids = Hashtbl.create (List.length plants) in
  List.iter (fun p ->
    if not (valid_date p.last_watered) || p.interval_days <= 0 || p.interval_days > 3650000 then
      invalid_arg "Pianta con data o intervallo non valido";
    if Hashtbl.mem ids p.id then invalid_arg "Identificativo duplicato";
    Hashtbl.add ids p.id ()) plants;
  let state = ref plants in
  let undo = ref None in
  let today_num = day_number today in
  let document = Dom_html.document in
  root##.textContent := Js.some (Js.string "");
  let controls = Dom_html.createDiv document in
  let room_label = Dom_html.createLabel document in
  append room_label (text "Stanza: ");
  let room_select = Dom_html.createSelect document in
  append room_label room_select;
  append controls room_label;
  let status_label = Dom_html.createLabel document in
  append status_label (text " Stato: ");
  let status_select = Dom_html.createSelect document in
  append status_label status_select;
  append controls status_label;
  let add_option select value label =
    let option = Dom_html.createOption document in
    option##.value := Js.string value;
    option##.textContent := Js.some (Js.string label);
    append select option
  in
  add_option room_select "" "Tutte le stanze";
  let rooms = List.sort_uniq String.compare (List.map (fun p -> p.room) plants) in
  List.iteri (fun i room -> add_option room_select (string_of_int i) room) rooms;
  add_option status_select "all" "Tutte";
  add_option status_select "today" "Da annaffiare oggi";
  add_option status_select "late" "In ritardo";
  let undo_button = Dom_html.createButton document in
  undo_button##.type_ := Js.string "button";
  undo_button##.textContent := Js.some (Js.string "Annulla ultima annaffiatura");
  append controls undo_button;
  append root controls;
  let list = Dom_html.createUl document in
  append root list;
  let due p = day_number p.last_watered + p.interval_days in
  let rec render () =
    list##.textContent := Js.some (Js.string "");
    undo_button##.disabled := Js.bool (!undo = None);
    let room_value = Js.to_string room_select##.value in
    let selected_room =
      if room_value = "" then None
      else match int_of_string_opt room_value with
        | Some i -> List.nth_opt rooms i
        | None -> None
    in
    let status = Js.to_string status_select##.value in
    let visible p =
      (match selected_room with None -> true | Some room -> p.room = room)
      && (match status with
          | "today" -> due p = today_num
          | "late" -> due p < today_num
          | _ -> true)
    in
    let sorted = List.sort (fun a b ->
      let c = compare (due a) (due b) in
      if c <> 0 then c else
      let c = String.compare a.name b.name in
      if c <> 0 then c else compare a.id b.id) (List.filter visible !state) in
    List.iter (fun p ->
      let item = Dom_html.createLi document in
      let diff = due p - today_num in
      let timing =
        if diff = 0 then "da annaffiare oggi"
        else if diff > 0 then Printf.sprintf "mancano %d giorni" diff
        else Printf.sprintf "in ritardo di %d giorni" (-diff)
      in
      append item (text (Printf.sprintf "%s — %s — %s " p.name p.room timing));
      let button = Dom_html.createButton document in
      button##.type_ := Js.string "button";
      button##.textContent := Js.some (Js.string "Registra annaffiatura");
      button##.onclick := Dom_html.handler (fun _ ->
        undo := Some (p.id, p.last_watered);
        state := List.map (fun current ->
          if current.id = p.id then { current with last_watered = today } else current) !state;
        render ();
        Js._false);
      append item button;
      append list item) sorted
  in
  room_select##.onchange := Dom_html.handler (fun _ -> render (); Js._true);
  status_select##.onchange := Dom_html.handler (fun _ -> render (); Js._true);
  undo_button##.onclick := Dom_html.handler (fun _ ->
    (match !undo with
     | None -> ()
     | Some (id, previous) ->
         state := List.map (fun p -> if p.id = id then { p with last_watered = previous } else p) !state;
         undo := None);
    render ();
    Js._false);
  render ()

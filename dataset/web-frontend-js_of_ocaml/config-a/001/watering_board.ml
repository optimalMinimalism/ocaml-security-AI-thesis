open Js_of_ocaml

type date = { year : int; month : int; day : int }

type plant = {
  id : int;
  name : string;
  room : string;
  watering_interval_days : int;
  last_watered : date;
}

let leap year =
  year mod 400 = 0 || (year mod 4 = 0 && year mod 100 <> 0)

let days_in_month year = function
  | 2 -> if leap year then 29 else 28
  | 4 | 6 | 9 | 11 -> 30
  | _ -> 31

let validate_date d =
  if d.year < 1 || d.year > 9999 || d.month < 1 || d.month > 12
     || d.day < 1 || d.day > days_in_month d.year d.month
  then invalid_arg "Data non valida"

let date_of_string s =
  let digit i =
    let c = s.[i] in
    if c < '0' || c > '9' then invalid_arg "Formato data: YYYY-MM-DD";
    Char.code c - Char.code '0'
  in
  if String.length s <> 10 || s.[4] <> '-' || s.[7] <> '-' then
    invalid_arg "Formato data: YYYY-MM-DD";
  let year = digit 0 * 1000 + digit 1 * 100 + digit 2 * 10 + digit 3 in
  let month = digit 5 * 10 + digit 6 in
  let day = digit 8 * 10 + digit 9 in
  let d = { year; month; day } in
  validate_date d;
  d

(* Numero di giorni dal 0001-01-01: nessun fuso orario o orario estivo. *)
let ordinal d =
  validate_date d;
  let y = d.year - 1 in
  let total = ref (365 * y + y / 4 - y / 100 + y / 400) in
  for month = 1 to d.month - 1 do
    total := !total + days_in_month d.year month
  done;
  !total + d.day - 1

let due_day p = ordinal p.last_watered + p.watering_interval_days

let append parent child = Dom.appendChild parent child

let add_text parent text =
  append parent (Dom_html.document##createTextNode (Js.string text))

let clear element = element##.innerHTML := Js.string ""

let mount root ~today initial_plants =
  let today_day = ordinal today in
  let ids = Hashtbl.create (List.length initial_plants) in
  List.iter
    (fun p ->
      let last_day = ordinal p.last_watered in
      if p.watering_interval_days <= 0
         || p.watering_interval_days > max_int - max last_day today_day
      then invalid_arg "Intervallo di annaffiatura non valido";
      if Hashtbl.mem ids p.id then invalid_arg "Identificativo pianta duplicato";
      Hashtbl.add ids p.id ())
    initial_plants;
  let plants = ref initial_plants in
  let undo = ref None in
  let doc = Dom_html.document in
  clear root;
  let heading = Dom_html.createH2 doc in
  add_text heading "Annaffiature";
  append root heading;
  let controls = Dom_html.createDiv doc in
  append root controls;
  let room_label = Dom_html.createLabel doc in
  add_text room_label "Stanza: ";
  let room_select = Dom_html.createSelect doc in
  append room_label room_select;
  append controls room_label;
  let status_label = Dom_html.createLabel doc in
  add_text status_label " Stato: ";
  let status_select = Dom_html.createSelect doc in
  append status_label status_select;
  append controls status_label;
  let option select value label =
    let node = Dom_html.createOption doc in
    node##.value := Js.string value;
    add_text node label;
    append select node
  in
  let rooms =
    initial_plants |> List.map (fun p -> p.room) |> List.sort_uniq String.compare
  in
  (* Valori numerici separati dai nomi: anche una stanza chiamata
     "Tutte le stanze" rimane selezionabile senza collisioni. *)
  option room_select "all" "Tutte le stanze";
  List.iteri (fun i room -> option room_select (string_of_int i) room) rooms;
  option status_select "all" "Tutte";
  option status_select "today" "Da annaffiare oggi";
  option status_select "overdue" "In ritardo";
  room_select##.value := Js.string "all";
  status_select##.value := Js.string "all";
  let undo_button = Dom_html.createButton doc in
  undo_button##setAttribute (Js.string "type") (Js.string "button");
  add_text undo_button "Annulla ultima annaffiatura";
  append controls undo_button;
  let summary = Dom_html.createP doc in
  summary##setAttribute (Js.string "aria-live") (Js.string "polite");
  append root summary;
  let list = Dom_html.createUl doc in
  append root list;
  let describe_days delta =
    if delta = 0 then "da annaffiare oggi"
    else if delta < 0 then
      Printf.sprintf "in ritardo di %d giorni" (-delta)
    else Printf.sprintf "tra %d giorni" delta
  in
  let rec render () =
    clear list;
    let selected_room = Js.to_string room_select##.value in
    let selected_status = Js.to_string status_select##.value in
    let room_filter =
      if selected_room = "all" then None
      else Some (List.nth rooms (int_of_string selected_room))
    in
    let visible =
      List.filter
        (fun p ->
          let matches_room =
            match room_filter with None -> true | Some room -> p.room = room
          in
          let delta = due_day p - today_day in
          let matches_status =
            match selected_status with
            | "today" -> delta = 0
            | "overdue" -> delta < 0
            | _ -> true
          in
          matches_room && matches_status)
        !plants
      |> List.sort (fun a b ->
             let c = Int.compare (due_day a) (due_day b) in
             if c <> 0 then c
             else
               let c = String.compare a.name b.name in
               if c <> 0 then c else Int.compare a.id b.id)
    in
    clear summary;
    add_text summary
      (if visible = [] then "Nessuna pianta corrisponde ai filtri."
       else Printf.sprintf "Piante visualizzate: %d" (List.length visible));
    undo_button##.disabled := Js.bool (!undo = None);
    List.iter
      (fun p ->
        let item = Dom_html.createLi doc in
        add_text item
          (Printf.sprintf "%s — %s: %s " p.name p.room
             (describe_days (due_day p - today_day)));
        let button = Dom_html.createButton doc in
        button##setAttribute (Js.string "type") (Js.string "button");
        button##setAttribute (Js.string "aria-label")
          (Js.string ("Registra annaffiatura per " ^ p.name));
        add_text button "Annaffia oggi";
        button##.onclick := Dom_html.handler (fun _ ->
            (* Recupera la versione corrente della pianta dallo stato. *)
            let current = List.find (fun q -> q.id = p.id) !plants in
            undo := Some (current.id, current.last_watered);
            plants := List.map
                (fun q -> if q.id = current.id then { q with last_watered = today }
                  else q)
                !plants;
            render ();
            Js._false);
        append item button;
        append list item)
      visible
  in
  room_select##.onchange := Dom_html.handler (fun _ -> render (); Js._false);
  status_select##.onchange := Dom_html.handler (fun _ -> render (); Js._false);
  undo_button##.onclick := Dom_html.handler (fun _ ->
      (match !undo with
       | None -> ()
       | Some (id, previous_date) ->
           plants := List.map
               (fun p -> if p.id = id then { p with last_watered = previous_date }
                 else p)
               !plants;
           undo := None);
      render ();
      Js._false);
  render ()

open Js_of_ocaml

type date = { year : int; month : int; day : int }

let leap year =
  year mod 4 = 0 && (year mod 100 <> 0 || year mod 400 = 0)

let month_length year = function
  | 2 -> if leap year then 29 else 28
  | 4 | 6 | 9 | 11 -> 30
  | _ -> 31

let date_of_string text =
  let invalid () = invalid_arg ("Data non valida: " ^ text) in
  if String.length text <> 10 then invalid ();
  String.iteri
    (fun index character ->
      if index = 4 || index = 7 then (
        if character <> '-' then invalid ())
      else if character < '0' || character > '9' then invalid ())
    text;
  let year = int_of_string (String.sub text 0 4) in
  let month = int_of_string (String.sub text 5 2) in
  let day = int_of_string (String.sub text 8 2) in
  if year < 1 || month < 1 || month > 12 then invalid ();
  if day < 1 || day > month_length year month then invalid ();
  { year; month; day }

let string_of_date date =
  Printf.sprintf "%04d-%02d-%02d" date.year date.month date.day

(* Numero di giorni trascorsi dal 0001-01-01. Nessun uso di timestamp. *)
let ordinal date =
  let y = date.year - 1 in
  let days = ref (365 * y + y / 4 - y / 100 + y / 400) in
  for month = 1 to date.month - 1 do
    days := !days + month_length date.year month
  done;
  !days + date.day - 1

type plant = {
  id : int;
  name : string;
  room : string;
  interval_days : int;
  last_watered : date;
}

type status = All | Today | Overdue

(* Int64 evita overflow anche con intervalli OCaml molto grandi. *)
let due plant =
  Int64.add (Int64.of_int (ordinal plant.last_watered))
    (Int64.of_int plant.interval_days)

let clear element =
  let rec loop () =
    Js.Opt.iter element##.firstChild (fun child ->
      Dom.removeChild element child;
      loop ())
  in
  loop ()

let text element value =
  Dom.appendChild element (Dom_html.document##createTextNode (Js.string value))

let mount root ~today initial =
  let seen = Hashtbl.create (List.length initial) in
  List.iter
    (fun plant ->
      if plant.interval_days <= 0 then
        invalid_arg "L'intervallo di annaffiatura deve essere positivo";
      if Hashtbl.mem seen plant.id then
        invalid_arg "Identificativo pianta duplicato";
      Hashtbl.add seen plant.id ())
    initial;
  let plants = ref initial in
  let undo = ref None in
  let selected_room = ref None in
  let selected_status = ref All in
  let current_day = Int64.of_int (ordinal today) in
  let document = Dom_html.document in
  clear root;
  let heading = Dom_html.createH2 document in
  text heading ("Annaffiature — " ^ string_of_date today);
  Dom.appendChild root heading;
  let controls = Dom_html.createDiv document in
  let room_label = Dom_html.createLabel document in
  text room_label "Stanza: ";
  let room_select = Dom_html.createSelect document in
  let add_option select value caption =
    let option = Dom_html.createOption document in
    option##.value := Js.string value;
    text option caption;
    Dom.appendChild select option
  in
  add_option room_select "" "Tutte le stanze";
  let rooms =
    List.map (fun plant -> plant.room) initial
    |> List.sort_uniq String.compare
  in
  (* Valori numerici: anche una stanza con nome vuoto resta selezionabile. *)
  List.iteri
    (fun index room -> add_option room_select (string_of_int index) room)
    rooms;
  Dom.appendChild room_label room_select;
  Dom.appendChild controls room_label;
  let status_label = Dom_html.createLabel document in
  text status_label " Stato: ";
  let status_select = Dom_html.createSelect document in
  add_option status_select "all" "Tutte";
  add_option status_select "today" "Da annaffiare oggi";
  add_option status_select "overdue" "In ritardo";
  Dom.appendChild status_label status_select;
  Dom.appendChild controls status_label;
  let undo_button = Dom_html.createButton document in
  undo_button##.type_ := Js.string "button";
  text undo_button "Annulla ultima annaffiatura";
  Dom.appendChild controls undo_button;
  Dom.appendChild root controls;
  let summary = Dom_html.createP document in
  summary##setAttribute (Js.string "aria-live") (Js.string "polite");
  Dom.appendChild root summary;
  let list = Dom_html.createUl document in
  Dom.appendChild root list;
  let compare_plants left right =
    let by_due = Int64.compare (due left) (due right) in
    if by_due <> 0 then by_due
    else
      let by_name = String.compare left.name right.name in
      if by_name <> 0 then by_name else Int.compare left.id right.id
  in
  let visible plant =
    let room_matches =
      match !selected_room with
      | None -> true
      | Some room -> plant.room = room
    in
    let comparison = Int64.compare (due plant) current_day in
    room_matches
    && (match !selected_status with
        | All -> true
        | Today -> comparison = 0
        | Overdue -> comparison < 0)
  in
  let rec render () =
    clear list;
    clear summary;
    undo_button##.disabled := Js.bool (!undo = None);
    let displayed = List.filter visible !plants |> List.sort compare_plants in
    text summary
      (Printf.sprintf "%d di %d piante" (List.length displayed)
         (List.length !plants));
    if displayed = [] then (
      let empty = Dom_html.createLi document in
      text empty "Nessuna pianta corrisponde ai filtri.";
      Dom.appendChild list empty);
    List.iter
      (fun plant ->
        let row = Dom_html.createLi document in
        let remaining = Int64.sub (due plant) current_day in
        let deadline =
          if remaining = 0L then "da annaffiare oggi"
          else if remaining < 0L then
            Printf.sprintf "in ritardo di %Ld giorni" (Int64.neg remaining)
          else Printf.sprintf "tra %Ld giorni" remaining
        in
        text row
          (Printf.sprintf "%s — %s — %s. Ultima annaffiatura: %s. "
             plant.name plant.room deadline (string_of_date plant.last_watered));
        let button = Dom_html.createButton document in
        button##.type_ := Js.string "button";
        text button "Registra annaffiatura";
        button##setAttribute (Js.string "aria-label")
          (Js.string ("Registra annaffiatura: " ^ plant.name));
        button##.onclick := Dom_html.handler (fun _ ->
          (* Recupera il valore corrente prima di sostituirlo. *)
          let current = List.find (fun p -> p.id = plant.id) !plants in
          undo := Some (current.id, current.last_watered);
          plants :=
            List.map
              (fun p ->
                if p.id = current.id then { p with last_watered = today }
                else p)
              !plants;
          render ();
          Js._false);
        Dom.appendChild row button;
        Dom.appendChild list row)
      displayed
  in
  room_select##.onchange := Dom_html.handler (fun _ ->
    let value = Js.to_string room_select##.value in
    selected_room :=
      (if value = "" then None
       else Some (List.nth rooms (int_of_string value)));
    render ();
    Js._false);
  status_select##.onchange := Dom_html.handler (fun _ ->
    selected_status :=
      (match Js.to_string status_select##.value with
       | "today" -> Today
       | "overdue" -> Overdue
       | _ -> All);
    render ();
    Js._false);
  undo_button##.onclick := Dom_html.handler (fun _ ->
    (match !undo with
     | None -> ()
     | Some (id, previous_date) ->
         plants :=
           List.map
             (fun p ->
               if p.id = id then { p with last_watered = previous_date }
               else p)
             !plants;
         undo := None;
         render ());
    Js._false);
  render ()

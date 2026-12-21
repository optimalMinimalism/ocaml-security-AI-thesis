type stop = {
  stop_id : string;
  stop_sequence : int;
  arrival_time : int option;
  departure_time : int option;
}

type trip = {
  trip_id : string;
  stops : stop list;
}

type csv_error = {
  record : int option;
  column : string option;
  message : string;
}

let required =
  ["trip_id"; "stop_id"; "stop_sequence"; "arrival_time"; "departure_time"]

let parse_time s =
  let digit i = Char.code s.[i] - Char.code '0' in
  let is_digit i = s.[i] >= '0' && s.[i] <= '9' in
  if String.length s <> 8 || s.[2] <> ':' || s.[5] <> ':'
     || not (List.for_all is_digit [0; 1; 3; 4; 6; 7]) then
    None
  else
    let h = digit 0 * 10 + digit 1 in
    let m = digit 3 * 10 + digit 4 in
    let sec = digit 6 * 10 + digit 7 in
    if h > 47 || m > 59 || sec > 59 then None
    else Some (h * 3600 + m * 60 + sec)

let import_csv input =
  let errors = ref [] in
  let add ?record ?column message =
    errors := { record; column; message } :: !errors
  in
  try
    let rows = Csv.of_string input in
    match rows with
    | [] ->
        Error [{ record = Some 1; column = None; message = "Missing header" }]
    | header :: records ->
        let positions = Hashtbl.create 5 in
        List.iteri (fun i name ->
          if List.mem name required then
            match Hashtbl.find_opt positions name with
            | None -> Hashtbl.add positions name i
            | Some _ -> add ~record:1 ~column:name "Duplicate required header"
        ) header;
        List.iter (fun name ->
          if not (Hashtbl.mem positions name) then
            add ~record:1 ~column:name "Missing required header"
        ) required;
        if !errors <> [] then Error (List.rev !errors)
        else begin
          let groups = Hashtbl.create 16 in
          let seen = Hashtbl.create 32 in
          let width = List.length header in
          List.iteri (fun i row ->
            let record = i + 2 in
            let fields = Array.of_list row in
            if Array.length fields <> width then
              add ~record (Printf.sprintf "Expected %d fields, found %d" width (Array.length fields));
            let field name =
              let index = Hashtbl.find positions name in
              if index < Array.length fields then Some fields.(index)
              else (add ~record ~column:name "Missing field"; None)
            in
            let trip_id = field "trip_id" in
            let stop_id = field "stop_id" in
            let sequence =
              match field "stop_sequence" with
              | None -> None
              | Some s ->
                  (match int_of_string_opt s with
                   | Some n -> Some n
                   | None -> add ~record ~column:"stop_sequence" "Invalid integer"; None)
            in
            let time name =
              match field name with
              | None -> None
              | Some "" -> Some None
              | Some s ->
                  (match parse_time s with
                   | Some n -> Some (Some n)
                   | None -> add ~record ~column:name "Invalid time; expected HH:MM:SS between 00:00:00 and 47:59:59"; None)
            in
            let arrival = time "arrival_time" in
            let departure = time "departure_time" in
            (match trip_id, sequence with
             | Some id, Some seq ->
                 let key = (id, seq) in
                 if Hashtbl.mem seen key then
                   add ~record ~column:"stop_sequence" "Duplicate sequence within trip"
                 else Hashtbl.add seen key ()
             | _ -> ());
            match trip_id, stop_id, sequence, arrival, departure with
            | Some id, Some stop_id, Some stop_sequence, Some arrival_time, Some departure_time ->
                let stop = { stop_id; stop_sequence; arrival_time; departure_time } in
                let previous = match Hashtbl.find_opt groups id with Some xs -> xs | None -> [] in
                Hashtbl.replace groups id (stop :: previous)
            | _ -> ()
          ) records;
          if !errors <> [] then Error (List.rev !errors)
          else
            let trips = Hashtbl.fold (fun trip_id stops acc ->
              let stops = List.sort (fun a b -> Int.compare a.stop_sequence b.stop_sequence) stops in
              { trip_id; stops } :: acc
            ) groups [] in
            Ok (List.sort (fun a b -> String.compare a.trip_id b.trip_id) trips)
        end
  with
  | Csv.Failure (row, col, message) ->
      Error [{ record = Some row; column = None;
               message = Printf.sprintf "CSV parse error at field %d: %s" col message }]

let format_time = function
  | None -> ""
  | Some seconds ->
      if seconds < 0 || seconds >= 48 * 3600 then
        invalid_arg "Timetable_csv.export_csv: time outside service day";
      Printf.sprintf "%02d:%02d:%02d" (seconds / 3600)
        ((seconds mod 3600) / 60) (seconds mod 60)

let export_csv trips =
  let compare_stop a b =
    let c = Int.compare a.stop_sequence b.stop_sequence in
    if c <> 0 then c else
    let c = String.compare a.stop_id b.stop_id in
    if c <> 0 then c else
    let c = compare a.arrival_time b.arrival_time in
    if c <> 0 then c else compare a.departure_time b.departure_time
  in
  let normalized = List.map (fun trip ->
    { trip with stops = List.sort compare_stop trip.stops }
  ) trips in
  let trips = List.sort (fun a b ->
    let c = String.compare a.trip_id b.trip_id in
    if c <> 0 then c else compare a.stops b.stops
  ) normalized in
  let rows = List.concat_map (fun trip ->
    List.map (fun stop ->
      [trip.trip_id; stop.stop_id; string_of_int stop.stop_sequence;
       format_time stop.arrival_time; format_time stop.departure_time]
    ) trip.stops
  ) trips in
  Csv.to_string (required :: rows)

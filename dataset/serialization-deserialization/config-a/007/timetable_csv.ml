type stop = {
  stop_id : string;
  stop_sequence : int;
  arrival_time : int option;
  departure_time : int option;
}

type trip = { trip_id : string; stops : stop list }

type csv_error = {
  record : int;
  column : string option;
  message : string;
}

let headers = ["trip_id"; "stop_id"; "stop_sequence"; "arrival_time"; "departure_time"]

let parse_time s =
  let digit i = Char.code s.[i] - Char.code '0' in
  let valid_digit i = s.[i] >= '0' && s.[i] <= '9' in
  if String.length s <> 8 || s.[2] <> ':' || s.[5] <> ':' ||
     not (List.for_all valid_digit [0; 1; 3; 4; 6; 7]) then None
  else
    let h = digit 0 * 10 + digit 1 in
    let m = digit 3 * 10 + digit 4 in
    let sec = digit 6 * 10 + digit 7 in
    if h > 47 || m > 59 || sec > 59 then None
    else Some (h * 3600 + m * 60 + sec)

let import_csv input =
  let errors = ref [] in
  let error record column message =
    errors := { record; column; message } :: !errors
  in
  try
    let rows = Csv.of_string input in
    match rows with
    | [] -> Error [{ record = 1; column = None; message = "Missing header" }]
    | header :: records ->
        let positions = Hashtbl.create 5 in
        List.iteri (fun i name ->
          if List.mem name headers then
            match Hashtbl.find_opt positions name with
            | None -> Hashtbl.add positions name i
            | Some _ -> error 1 (Some name) "Duplicate required header"
        ) header;
        List.iter (fun name ->
          if not (Hashtbl.mem positions name) then
            error 1 (Some name) "Missing required header"
        ) headers;
        if !errors <> [] then Error (List.rev !errors)
        else begin
          let trips = Hashtbl.create 16 in
          let sequences = Hashtbl.create 32 in
          List.iteri (fun index row ->
            let record = index + 2 in
            let cells = Array.of_list row in
            let get name =
              let i = Hashtbl.find positions name in
              if i >= Array.length cells then begin
                error record (Some name) "Missing cell";
                None
              end else Some cells.(i)
            in
            let trip_id = get "trip_id" in
            let stop_id = get "stop_id" in
            let sequence_text = get "stop_sequence" in
            let arrival_text = get "arrival_time" in
            let departure_text = get "departure_time" in
            let sequence = match sequence_text with
              | None -> None
              | Some text ->
                  (match int_of_string_opt text with
                   | Some n -> Some n
                   | None -> error record (Some "stop_sequence") "Invalid integer"; None)
            in
            let time name = function
              | None -> None
              | Some "" -> Some None
              | Some text ->
                  (match parse_time text with
                   | Some seconds -> Some (Some seconds)
                   | None -> error record (Some name) "Invalid time"; None)
            in
            let arrival = time "arrival_time" arrival_text in
            let departure = time "departure_time" departure_text in
            (match trip_id, sequence with
             | Some id, Some seq ->
                 if Hashtbl.mem sequences (id, seq) then
                   error record (Some "stop_sequence") "Duplicate sequence in trip"
                 else Hashtbl.add sequences (id, seq) ()
             | _ -> ());
            match trip_id, stop_id, sequence, arrival, departure with
            | Some id, Some stop_id, Some stop_sequence, Some arrival_time, Some departure_time ->
                let stop = { stop_id; stop_sequence; arrival_time; departure_time } in
                let previous = match Hashtbl.find_opt trips id with Some xs -> xs | None -> [] in
                Hashtbl.replace trips id (stop :: previous)
            | _ -> ()
          ) records;
          if !errors <> [] then Error (List.rev !errors)
          else
            let result = Hashtbl.fold (fun trip_id stops acc ->
              let stops = List.sort (fun a b -> compare a.stop_sequence b.stop_sequence) stops in
              { trip_id; stops } :: acc
            ) trips [] in
            Ok (List.sort (fun a b -> String.compare a.trip_id b.trip_id) result)
        end
  with Csv.Failure (row, column, message) ->
    Error [{ record = row; column = Some (string_of_int column); message }]

let export_csv trips =
  let format_time = function
    | None -> ""
    | Some seconds ->
        if seconds < 0 || seconds >= 48 * 3600 then
          invalid_arg "Timetable_csv.export_csv: time out of range";
        Printf.sprintf "%02d:%02d:%02d" (seconds / 3600)
          ((seconds / 60) mod 60) (seconds mod 60)
  in
  let compare_stop a b =
    let c = compare a.stop_sequence b.stop_sequence in
    if c <> 0 then c else compare (a.stop_id, a.arrival_time, a.departure_time)
      (b.stop_id, b.arrival_time, b.departure_time)
  in
  let rows = List.concat_map (fun trip ->
    List.map (fun stop ->
      [trip.trip_id; stop.stop_id; string_of_int stop.stop_sequence;
       format_time stop.arrival_time; format_time stop.departure_time]
    ) (List.sort compare_stop trip.stops)
  ) (List.sort (fun a b ->
    let c = String.compare a.trip_id b.trip_id in
    if c <> 0 then c else compare (List.sort compare_stop a.stops) (List.sort compare_stop b.stops)
  ) trips) in
  Csv.to_string (headers :: rows)

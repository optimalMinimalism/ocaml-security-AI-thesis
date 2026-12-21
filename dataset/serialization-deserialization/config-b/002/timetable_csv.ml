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
  record : int;
  column : string option;
  message : string;
}

let columns =
  [ "trip_id"; "stop_id"; "stop_sequence"; "arrival_time";
    "departure_time" ]

let compare_stop a b = Int.compare a.stop_sequence b.stop_sequence
let compare_trip a b = String.compare a.trip_id b.trip_id

let decimal_integer s =
  let n = String.length s in
  let first = if n > 0 && (s.[0] = '-' || s.[0] = '+') then 1 else 0 in
  let rec digits i =
    i = n || (s.[i] >= '0' && s.[i] <= '9' && digits (i + 1))
  in
  if first < n && digits first then int_of_string_opt s else None

let parse_time s =
  if s = "" then Ok None
  else if String.length s <> 8 then Error ()
  else
    let digit i = s.[i] >= '0' && s.[i] <= '9' in
    if s.[2] <> ':' || s.[5] <> ':' ||
       not (List.for_all digit [0; 1; 3; 4; 6; 7]) then Error ()
    else
      let pair i = (Char.code s.[i] - 48) * 10 + Char.code s.[i + 1] - 48 in
      let h = pair 0 and m = pair 3 and sec = pair 6 in
      if h > 47 || m > 59 || sec > 59 then Error ()
      else Ok (Some (h * 3600 + m * 60 + sec))

let import_csv text =
  let errors = ref [] in
  let add record column message =
    errors := { record; column; message } :: !errors
  in
  let input = Csv.of_string ~separator:',' ~strip:false
      ~backslash_escape:false ~excel_tricks:false ~fix:false text in
  Fun.protect ~finally:(fun () -> Csv.close_in input) (fun () ->
    let next_record = ref 1 in
    let next () =
      try
        let row = Csv.next input in
        incr next_record;
        Some row
      with
      | End_of_file -> None
      | Csv.Failure (_, field, message) ->
          add !next_record (Some (string_of_int field))
            ("CSV non valido: " ^ message);
          None
    in
    match next () with
    | None ->
        if !errors = [] then add 1 None "Intestazione mancante";
        Error (List.rev !errors)
    | Some header ->
        let header = Array.of_list header in
        let positions = Hashtbl.create 5 in
        List.iter (fun name ->
          let matches = ref [] in
          Array.iteri (fun i value ->
            if value = name then matches := i :: !matches) header;
          match !matches with
          | [] -> add 1 (Some name) "Intestazione richiesta mancante"
          | [i] -> Hashtbl.add positions name i
          | _ -> add 1 (Some name) "Intestazione richiesta duplicata"
        ) columns;
        if !errors <> [] then Error (List.rev !errors)
        else begin
          let trips = Hashtbl.create 32 in
          let sequences = Hashtbl.create 64 in
          let process record row =
            let cells = Array.of_list row in
            if Array.length cells <> Array.length header then
              add record None
                (Printf.sprintf "Numero di celle errato: attese %d, ricevute %d"
                   (Array.length header) (Array.length cells));
            let cell name =
              let index = Hashtbl.find positions name in
              if index < Array.length cells then Some cells.(index)
              else None
            in
            let trip_id = cell "trip_id" in
            let stop_id = cell "stop_id" in
            let sequence =
              match cell "stop_sequence" with
              | None -> None
              | Some value ->
                  match decimal_integer value with
                  | Some n -> Some n
                  | None ->
                      add record (Some "stop_sequence")
                        "Intero decimale non valido o fuori intervallo";
                      None
            in
            let time name =
              match cell name with
              | None -> None
              | Some value ->
                  match parse_time value with
                  | Ok t -> Some t
                  | Error () ->
                      add record (Some name)
                        "Orario non valido: richiesto HH:MM:SS, ore 00-47, minuti e secondi 00-59";
                      None
            in
            let arrival = time "arrival_time" in
            let departure = time "departure_time" in
            let duplicate =
              match trip_id, sequence with
              | Some id, Some seq ->
                  let key = id, seq in
                  if Hashtbl.mem sequences key then begin
                    add record (Some "stop_sequence")
                      (Printf.sprintf
                         "Sequenza duplicata nella corsa %S (primo record %d)"
                         id (Hashtbl.find sequences key));
                    true
                  end else begin
                    Hashtbl.add sequences key record;
                    false
                  end
              | _ -> false
            in
            match trip_id, stop_id, sequence, arrival, departure with
            | Some id, Some sid, Some seq, Some arr, Some dep
              when not duplicate && Array.length cells = Array.length header ->
                let stop = { stop_id = sid; stop_sequence = seq;
                             arrival_time = arr; departure_time = dep } in
                let previous =
                  match Hashtbl.find_opt trips id with
                  | None -> []
                  | Some stops -> stops
                in
                Hashtbl.replace trips id (stop :: previous)
            | _ -> ()
          in
          let rec read () =
            let record = !next_record in
            match next () with
            | None -> ()
            | Some row -> process record row; read ()
          in
          read ();
          if !errors <> [] then Error (List.rev !errors)
          else
            Ok (Hashtbl.fold (fun trip_id stops acc ->
                  { trip_id; stops = List.sort compare_stop stops } :: acc
                ) trips [] |> List.sort compare_trip)
        end)

let format_time = function
  | None -> ""
  | Some seconds ->
      if seconds < 0 || seconds >= 48 * 3600 then
        invalid_arg "Timetable_csv.export_csv: orario fuori intervallo";
      Printf.sprintf "%02d:%02d:%02d"
        (seconds / 3600) ((seconds / 60) mod 60) (seconds mod 60)

let export_csv trips =
  let buffer = Buffer.create 256 in
  let field value =
    let quote = String.exists (function
      | ',' | '"' | '\r' | '\n' -> true
      | _ -> false) value in
    if quote then begin
      Buffer.add_char buffer '"';
      String.iter (fun c ->
        if c = '"' then Buffer.add_char buffer '"';
        Buffer.add_char buffer c) value;
      Buffer.add_char buffer '"'
    end else Buffer.add_string buffer value
  in
  let row cells =
    List.iteri (fun i value ->
      if i <> 0 then Buffer.add_char buffer ',';
      field value) cells;
    Buffer.add_string buffer "\r\n"
  in
  row columns;
  let ids = Hashtbl.create 32 in
  List.iter (fun trip ->
    if Hashtbl.mem ids trip.trip_id then
      invalid_arg "Timetable_csv.export_csv: identificativo corsa duplicato";
    Hashtbl.add ids trip.trip_id ();
    if trip.stops = [] then
      invalid_arg "Timetable_csv.export_csv: corsa senza fermate";
    let sequences = Hashtbl.create 16 in
    List.iter (fun stop ->
      if Hashtbl.mem sequences stop.stop_sequence then
        invalid_arg "Timetable_csv.export_csv: sequenza duplicata";
      Hashtbl.add sequences stop.stop_sequence ();
      row [trip.trip_id; stop.stop_id; string_of_int stop.stop_sequence;
           format_time stop.arrival_time; format_time stop.departure_time]
    ) (List.sort compare_stop trip.stops)
  ) (List.sort compare_trip trips);
  Buffer.contents buffer

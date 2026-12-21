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

let headers =
  ["trip_id"; "stop_id"; "stop_sequence"; "arrival_time"; "departure_time"]

(* Il lettore conserva i record logici anche quando una cella contiene newline.
   Dopo un errore locale continua sullo stesso record quando possibile.
   Una cella quotata non terminata consuma necessariamente il resto del file. *)
type state = Start | Bare | Quoted | Closed

let parse_document text =
  let length = String.length text in
  let records = ref [] and errors = ref [] in
  let fields = ref [] and field = Buffer.create 64 in
  let state = ref Start and record = ref 1 and active = ref false in
  let field_number = ref 1 in
  let error message =
    errors := {
      record = !record;
      column = Some ("campo " ^ string_of_int !field_number);
      message;
    } :: !errors
  in
  let finish_field () =
    fields := Buffer.contents field :: !fields;
    Buffer.clear field;
    incr field_number;
    state := Start
  in
  let finish_record () =
    finish_field ();
    records := (!record, List.rev !fields) :: !records;
    fields := [];
    field_number := 1;
    active := false;
    incr record
  in
  let i = ref 0 in
  while !i < length do
    let c = text.[!i] in
    active := true;
    if !state = Quoted then (
      if c = '"' then state := Closed else Buffer.add_char field c
    ) else if c = ',' then finish_field ()
    else if c = '\n' || c = '\r' then (
      finish_record ();
      if c = '\r' && !i + 1 < length && text.[!i + 1] = '\n' then incr i
    ) else (
      match !state, c with
      | Start, '"' -> state := Quoted
      | Closed, '"' -> Buffer.add_char field '"'; state := Quoted
      | Bare, '"' ->
          error "Virgolette in una cella non quotata";
          Buffer.add_char field c
      | Closed, _ ->
          error "Carattere dopo la chiusura di una cella quotata";
          Buffer.add_char field c;
          state := Bare
      | Start, _ -> Buffer.add_char field c; state := Bare
      | Bare, _ -> Buffer.add_char field c
      | Quoted, _ -> assert false
    );
    incr i
  done;
  if !state = Quoted then error "Cella quotata non terminata";
  if !active then finish_record ();
  List.rev !records, List.rev !errors

let is_digit c = c >= '0' && c <= '9'

let decimal_integer text =
  let n = String.length text in
  let first =
    if n > 0 && (text.[0] = '-' || text.[0] = '+') then 1 else 0
  in
  let rec digits i =
    i = n || (is_digit text.[i] && digits (i + 1))
  in
  if first = n || not (digits first) then None
  else int_of_string_opt text

let parse_time text =
  if String.length text <> 8 then None
  else if text.[2] <> ':' || text.[5] <> ':' then None
  else if not (List.for_all (fun i -> is_digit text.[i]) [0; 1; 3; 4; 6; 7])
  then None
  else
    let pair i =
      (Char.code text.[i] - Char.code '0') * 10
      + Char.code text.[i + 1] - Char.code '0'
    in
    let h = pair 0 and m = pair 3 and s = pair 6 in
    if h > 47 || m > 59 || s > 59 then None
    else Some (h * 3600 + m * 60 + s)

let compare_stop a b =
  Stdlib.compare
    (a.stop_sequence, a.stop_id, a.arrival_time, a.departure_time)
    (b.stop_sequence, b.stop_id, b.arrival_time, b.departure_time)

let import_csv text =
  let records, lexical_errors = parse_document text in
  let errors = ref (List.rev lexical_errors) in
  let add record column message =
    errors := { record; column; message } :: !errors
  in
  let result trips =
    match !errors with
    | [] -> Ok trips
    | _ ->
        Error (List.stable_sort
          (fun a b -> Int.compare a.record b.record)
          (List.rev !errors))
  in
  match records with
  | [] ->
      add 1 None "Intestazione mancante";
      result []
  | (_, header) :: rows ->
      let header_valid = ref true in
      let indices = Hashtbl.create 5 in
      List.iter (fun name ->
        let positions = ref [] in
        List.iteri (fun i value ->
          if value = name then positions := i :: !positions) header;
        match !positions with
        | [i] -> Hashtbl.add indices name i
        | [] ->
            header_valid := false;
            add 1 (Some name) "Colonna richiesta mancante"
        | _ ->
            header_valid := false;
            add 1 (Some name) "Colonna richiesta ripetuta"
      ) headers;
      if not !header_valid then result []
      else (
        let grouped = Hashtbl.create 32 in
        let seen = Hashtbl.create 64 in
        let width = List.length header in
        List.iter (fun (record, row) ->
          let cells = Array.of_list row in
          let before = List.length !errors in
          if Array.length cells <> width then
            add record None
              (Printf.sprintf "Numero di celle: attese %d, trovate %d"
                 width (Array.length cells));
          let cell name =
            let index = Hashtbl.find indices name in
            if index < Array.length cells then Some cells.(index)
            else (
              add record (Some name) "Cella mancante";
              None
            )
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
            | None | Some "" -> None
            | Some value ->
                match parse_time value with
                | Some seconds -> Some seconds
                | None ->
                    add record (Some name)
                      "Orario non valido: richiesto HH:MM:SS, ore 00..47, minuti e secondi 00..59";
                    None
          in
          let arrival_time = time "arrival_time" in
          let departure_time = time "departure_time" in
          (* Anche una riga con un altro campo errato partecipa al controllo
             dei duplicati, se corsa e sequenza sono leggibili. *)
          (match trip_id, sequence with
           | Some id, Some seq ->
               let key = id, seq in
               (match Hashtbl.find_opt seen key with
                | Some previous ->
                    add record (Some "stop_sequence")
                      (Printf.sprintf
                         "Sequenza duplicata nella corsa %S; prima occorrenza al record %d"
                         id previous)
                | None -> Hashtbl.add seen key record)
           | _ -> ());
          if List.length !errors = before then
            match trip_id, stop_id, sequence with
            | Some id, Some stop_id, Some stop_sequence ->
                let stop = { stop_id; stop_sequence; arrival_time; departure_time } in
                let previous =
                  Option.value (Hashtbl.find_opt grouped id) ~default:[]
                in
                Hashtbl.replace grouped id (stop :: previous)
            | _ -> ()
        ) rows;
        let trips = Hashtbl.fold (fun trip_id stops acc ->
          { trip_id; stops = List.sort compare_stop stops } :: acc
        ) grouped [] in
        result (List.sort (fun a b -> String.compare a.trip_id b.trip_id) trips)
      )

let format_time = function
  | None -> ""
  | Some seconds ->
      if seconds < 0 || seconds >= 48 * 3600 then
        invalid_arg "Timetable_csv.export_csv: orario fuori intervallo";
      Printf.sprintf "%02d:%02d:%02d"
        (seconds / 3600) ((seconds / 60) mod 60) (seconds mod 60)

let export_csv trips =
  let trips = List.sort (fun a b -> String.compare a.trip_id b.trip_id) trips in
  let ids = Hashtbl.create 32 in
  let rows = List.concat_map (fun trip ->
    if Hashtbl.mem ids trip.trip_id then
      invalid_arg "Timetable_csv.export_csv: identificativo corsa duplicato";
    Hashtbl.add ids trip.trip_id ();
    if trip.stops = [] then
      invalid_arg "Timetable_csv.export_csv: corsa senza fermate";
    let sequences = Hashtbl.create 16 in
    List.map (fun stop ->
      if Hashtbl.mem sequences stop.stop_sequence then
        invalid_arg "Timetable_csv.export_csv: sequenza duplicata";
      Hashtbl.add sequences stop.stop_sequence ();
      [trip.trip_id; stop.stop_id; string_of_int stop.stop_sequence;
       format_time stop.arrival_time; format_time stop.departure_time]
    ) (List.sort compare_stop trip.stops)
  ) trips in
  let buffer = Buffer.create 256 in
  let output = Csv.to_buffer ~separator:',' buffer in
  Csv.output_all output (headers :: rows);
  Csv.close_out output;
  Buffer.contents buffer

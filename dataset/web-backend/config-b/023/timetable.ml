exception Invalid_data of string

let invalid message = raise (Invalid_data message)

type stop = { id : string; name : string }
type passage = { stop_id : string; minute_of_day : int }
type operational_status = { delay_minutes : int; cancelled : bool }
type trip = {
  id : string;
  days : int list;
  stops : passage list;
  mutable status : operational_status;
}
type schedule = {
  stops_by_id : (string, stop) Hashtbl.t;
  trips_by_id : (string, trip) Hashtbl.t;
}
type departure = {
  trip_id : string;
  stop_id : string;
  scheduled_minute : int;
  effective_minute : int;
}

let current : schedule option ref = ref None

let object_fields = function
  | `Assoc fields ->
      let seen = Hashtbl.create (List.length fields) in
      List.iter (fun (key, _) ->
        if Hashtbl.mem seen key then invalid ("Campo duplicato: " ^ key);
        Hashtbl.add seen key ()) fields;
      fields
  | _ -> invalid "Oggetto JSON atteso"

let field fields name =
  match List.assoc_opt name fields with
  | Some value -> value
  | None -> invalid ("Campo obbligatorio: " ^ name)

let as_list = function
  | `List values -> values
  | _ -> invalid "Array JSON atteso"

let as_string = function
  | `String value -> value
  | _ -> invalid "Stringa JSON attesa"

let as_int = function
  | `Int value -> value
  | _ -> invalid "Intero JSON atteso, rappresentabile come int OCaml"

let as_bool = function
  | `Bool value -> value
  | _ -> invalid "Booleano JSON atteso"

let bounded name low high value =
  if value < low || value > high then
    invalid (Printf.sprintf "%s deve essere tra %d e %d" name low high);
  value

let parse_stop json : stop =
  let fields = object_fields json in
  { id = as_string (field fields "id");
    name = as_string (field fields "name") }

let parse_passage stops_by_id json : passage =
  let fields = object_fields json in
  let stop_id = as_string (field fields "stop_id") in
  if not (Hashtbl.mem stops_by_id stop_id) then
    invalid ("Fermata inesistente nella corsa: " ^ stop_id);
  let minute_of_day =
    field fields "minute_of_day" |> as_int |> bounded "minute_of_day" 0 1439
  in
  { stop_id; minute_of_day }

let parse_trip stops_by_id json : trip =
  let fields = object_fields json in
  let id = as_string (field fields "id") in
  let days = field fields "days" |> as_list
    |> List.map (fun day -> bounded "day" 1 7 (as_int day)) in
  let stops = field fields "stops" |> as_list
    |> List.map (parse_passage stops_by_id) in
  { id; days; stops; status = { delay_minutes = 0; cancelled = false } }

let load path =
  let json = Yojson.Basic.from_file path in
  let fields = object_fields json in
  let stops_by_id = Hashtbl.create 32 in
  let trips_by_id = Hashtbl.create 32 in
  field fields "stops" |> as_list |> List.iter (fun json ->
    let (stop : stop) = parse_stop json in
    if Hashtbl.mem stops_by_id stop.id then
      invalid ("ID fermata duplicato: " ^ stop.id);
    Hashtbl.add stops_by_id stop.id stop);
  field fields "trips" |> as_list |> List.iter (fun json ->
    let (trip : trip) = parse_trip stops_by_id json in
    if Hashtbl.mem trips_by_id trip.id then
      invalid ("ID corsa duplicato: " ^ trip.id);
    Hashtbl.add trips_by_id trip.id trip);
  current := Some { stops_by_id; trips_by_id }

let schedule () =
  match !current with
  | Some value -> value
  | None -> failwith "Chiamare Timetable.load prima di Timetable.routes"

let json_response ?(status = `OK) value =
  Dream.json ~status (Yojson.Basic.to_string value)

let error status message =
  json_response ~status (`Assoc ["error", `String message])

let query request key =
  match Dream.query request key with
  | Some value -> value
  | None -> invalid ("Parametro obbligatorio: " ^ key)

let decimal name text =
  if text = "" then invalid ("Parametro intero non valido: " ^ name);
  String.iter (function
    | '0' .. '9' -> ()
    | _ -> invalid ("Parametro intero non valido: " ^ name)) text;
  match int_of_string_opt text with
  | Some value -> value
  | None -> invalid ("Parametro intero fuori intervallo: " ^ name)

let parse_time text =
  if String.length text <> 5 || text.[2] <> ':' then
    invalid "time deve avere formato HH:MM";
  let hour = String.sub text 0 2 |> decimal "ora" |> bounded "ora" 0 23 in
  let minute = String.sub text 3 2 |> decimal "minuti" |> bounded "minuti" 0 59 in
  hour * 60 + minute

let next_departures data stop_id day time limit =
  let results = Hashtbl.fold (fun _ (trip : trip) accumulated ->
    let status = trip.status in
    if status.cancelled || not (List.mem day trip.days) then accumulated
    else List.fold_left (fun accumulated (passage : passage) ->
      (* Il confronto prima della somma evita overflow anche con max_int. *)
      if passage.stop_id <> stop_id ||
         status.delay_minutes > 1439 - passage.minute_of_day then accumulated
      else
        let effective_minute = passage.minute_of_day + status.delay_minutes in
        if effective_minute < time then accumulated
        else {
          trip_id = trip.id;
          stop_id;
          scheduled_minute = passage.minute_of_day;
          effective_minute;
        } :: accumulated
    ) accumulated trip.stops
  ) data.trips_by_id [] in
  let sorted = List.sort (fun a b ->
    let result = Int.compare a.effective_minute b.effective_minute in
    if result <> 0 then result else String.compare a.trip_id b.trip_id
  ) results in
  let rec take remaining = function
    | _ when remaining = 0 -> []
    | [] -> []
    | head :: tail -> head :: take (remaining - 1) tail
  in
  take limit sorted

let departure_json (departure : departure) =
  `Assoc [
    "trip_id", `String departure.trip_id;
    "stop_id", `String departure.stop_id;
    "scheduled_minute", `Int departure.scheduled_minute;
    "effective_minute", `Int departure.effective_minute;
  ]

let get_departures request =
  let data = schedule () in
  let stop_id = Dream.param request "id" in
  if not (Hashtbl.mem data.stops_by_id stop_id) then
    error `Not_Found "Fermata inesistente"
  else
    try
      let day = query request "day" |> decimal "day" |> bounded "day" 1 7 in
      let time = query request "time" |> parse_time in
      let limit = query request "limit" |> decimal "limit" |> bounded "limit" 1 50 in
      next_departures data stop_id day time limit
      |> List.map departure_json
      |> fun departures -> json_response (`List departures)
    with Invalid_data message -> error `Bad_Request message

let parse_status body =
  let fields = Yojson.Basic.from_string body |> object_fields in
  if List.length fields <> 2 ||
     not (List.mem_assoc "delay_minutes" fields && List.mem_assoc "cancelled" fields)
  then invalid "Sono richiesti soltanto delay_minutes e cancelled";
  let delay_minutes = field fields "delay_minutes" |> as_int in
  if delay_minutes < 0 then invalid "delay_minutes deve essere non negativo";
  let cancelled = field fields "cancelled" |> as_bool in
  { delay_minutes; cancelled }

let put_status request =
  let data = schedule () in
  let trip_id = Dream.param request "id" in
  match Hashtbl.find_opt data.trips_by_id trip_id with
  | None -> error `Not_Found "Corsa inesistente"
  | Some trip ->
      Lwt.bind (Dream.body request) (fun body ->
        try
          let status = parse_status body in
          trip.status <- status;
          json_response (`Assoc [
            "trip_id", `String trip_id;
            "delay_minutes", `Int status.delay_minutes;
            "cancelled", `Bool status.cancelled;
          ])
        with
        | Invalid_data message -> error `Bad_Request message
        | Yojson.Json_error _ -> error `Bad_Request "JSON non valido")

let routes () =
  ignore (schedule ());
  [ Dream.get "/stops/:id/departures" get_departures;
    Dream.put "/trips/:id/status" put_status ]

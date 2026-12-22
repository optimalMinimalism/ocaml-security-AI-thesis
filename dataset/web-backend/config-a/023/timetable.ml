exception Invalid of string

let invalid message = raise (Invalid message)

type passage = {
  stop_id : string;
  minute_of_day : int;
}

type trip = {
  trip_id : string;
  days : int list;
  stops : passage list;
  mutable delay_minutes : int;
  mutable cancelled : bool;
}

type timetable = {
  stop_names : (string, string) Hashtbl.t;
  trips : (string, trip) Hashtbl.t;
}

type departure = {
  trip_id : string;
  stop_id : string;
  scheduled_minute : int;
  effective_minute : int;
}

let current : timetable option ref = ref None

let object_fields = function
  | `Assoc fields ->
      let seen = Hashtbl.create (List.length fields) in
      List.iter
        (fun (key, _) ->
          if Hashtbl.mem seen key then invalid ("Campo duplicato: " ^ key);
          Hashtbl.add seen key ())
        fields;
      fields
  | _ -> invalid "Oggetto JSON richiesto"

let field key fields =
  match List.assoc_opt key fields with
  | Some value -> value
  | None -> invalid ("Campo obbligatorio: " ^ key)

let string = function
  | `String value -> value
  | _ -> invalid "Stringa richiesta"

let identifier value =
  let value = string value in
  if value = "" then invalid "Identificativo vuoto";
  value

let integer = function
  | `Int value -> value
  | _ -> invalid "Intero richiesto"

let boolean = function
  | `Bool value -> value
  | _ -> invalid "Booleano richiesto"

let array = function
  | `List values -> values
  | _ -> invalid "Array richiesto"

let bounded label low high value =
  if value < low || value > high then invalid (label ^ " fuori intervallo");
  value

let parse_json text =
  try Yojson.Basic.from_string text with
  | Yojson.Json_error _ -> invalid "JSON non valido"

let load path =
  try
    let document =
      try Yojson.Basic.from_file path with
      | Yojson.Json_error _ -> invalid "JSON degli orari non valido"
    in
    let root = object_fields document in
    let stop_names = Hashtbl.create 32 in
    let trips = Hashtbl.create 64 in
    field "stops" root |> array
    |> List.iter (fun value ->
           let fields = object_fields value in
           let id = field "id" fields |> identifier in
           let name = field "name" fields |> string in
           if Hashtbl.mem stop_names id then invalid ("Fermata duplicata: " ^ id);
           Hashtbl.add stop_names id name);
    field "trips" root |> array
    |> List.iter (fun value ->
           let fields = object_fields value in
           let id = field "id" fields |> identifier in
           if Hashtbl.mem trips id then invalid ("Corsa duplicata: " ^ id);
           let days =
             field "days" fields |> array
             |> List.map (fun day -> integer day |> bounded "day" 1 7)
           in
           let stops =
             field "stops" fields |> array
             |> List.map (fun value ->
                    let fields = object_fields value in
                    let stop_id = field "stop_id" fields |> identifier in
                    if not (Hashtbl.mem stop_names stop_id) then
                      invalid ("Fermata sconosciuta: " ^ stop_id);
                    let minute_of_day =
                      field "minute_of_day" fields |> integer
                      |> bounded "minute_of_day" 0 1439
                    in
                    { stop_id; minute_of_day })
           in
           Hashtbl.add trips id
             { trip_id = id; days; stops; delay_minutes = 0; cancelled = false });
    current := Some { stop_names; trips }
  with Invalid message -> invalid_arg message

let json ?(status = `OK) value =
  Dream.json ~status (Yojson.Basic.to_string value)

let error status message = json ~status (`Assoc [ "error", `String message ])

let protect action =
  try action () with
  | Invalid message -> error `Bad_Request message

let with_timetable action =
  match !current with
  | Some timetable -> action timetable
  | None -> error `Service_Unavailable "Orario non caricato"

let required_query request key =
  match Dream.query request key with
  | Some value -> value
  | None -> invalid ("Parametro obbligatorio: " ^ key)

let decimal label value =
  if value = "" || not (String.for_all (fun c -> c >= '0' && c <= '9') value)
  then invalid (label ^ " deve essere un intero decimale");
  match int_of_string_opt value with
  | Some number -> number
  | None -> invalid (label ^ " fuori intervallo")

let parse_time value =
  if String.length value <> 5 || value.[2] <> ':' then
    invalid "time deve avere formato HH:MM";
  let hour = String.sub value 0 2 |> decimal "Ora" |> bounded "Ora" 0 23 in
  let minute = String.sub value 3 2 |> decimal "Minuti" |> bounded "Minuti" 0 59 in
  hour * 60 + minute

let take count values =
  let rec loop remaining acc = function
    | [] -> List.rev acc
    | _ when remaining = 0 -> List.rev acc
    | value :: rest -> loop (remaining - 1) (value :: acc) rest
  in
  loop count [] values

let departure_json (departure : departure) =
  `Assoc
    [ "trip_id", `String departure.trip_id;
      "stop_id", `String departure.stop_id;
      "scheduled_minute", `Int departure.scheduled_minute;
      "effective_minute", `Int departure.effective_minute ]

let departures request =
  with_timetable (fun timetable ->
      let stop_id = Dream.param request "id" in
      if not (Hashtbl.mem timetable.stop_names stop_id) then
        error `Not_Found "Fermata inesistente"
      else
        protect (fun () ->
            let day =
              required_query request "day" |> decimal "day" |> bounded "day" 1 7
            in
            let start = required_query request "time" |> parse_time in
            let limit =
              required_query request "limit" |> decimal "limit" |> bounded "limit" 1 50
            in
            let results = ref [] in
            Hashtbl.iter
              (fun _ (trip : trip) ->
                if not trip.cancelled && List.mem day trip.days then
                  List.iter
                    (fun (passage : passage) ->
                      (* Il confronto prima della somma evita overflow anche
                         per ritardi rappresentabili molto grandi. *)
                      if passage.stop_id = stop_id
                         && trip.delay_minutes <= 1439 - passage.minute_of_day
                      then
                        let effective_minute = passage.minute_of_day + trip.delay_minutes in
                        if effective_minute >= start then
                          results :=
                            { trip_id = trip.trip_id;
                              stop_id;
                              scheduled_minute = passage.minute_of_day;
                              effective_minute }
                            :: !results)
                    trip.stops)
              timetable.trips;
            let sorted =
              List.sort
                (fun (a : departure) (b : departure) ->
                  let order = Int.compare a.effective_minute b.effective_minute in
                  if order <> 0 then order else String.compare a.trip_id b.trip_id)
                !results
            in
            json (`List (List.map departure_json (take limit sorted)))))

let update_status request =
  with_timetable (fun timetable ->
      let id = Dream.param request "id" in
      match Hashtbl.find_opt timetable.trips id with
      | None -> error `Not_Found "Corsa inesistente"
      | Some trip ->
          Lwt.bind (Dream.body request) (fun body ->
              protect (fun () ->
                  let fields = parse_json body |> object_fields in
                  let delay_minutes = field "delay_minutes" fields |> integer in
                  if delay_minutes < 0 then invalid "delay_minutes deve essere non negativo";
                  let cancelled = field "cancelled" fields |> boolean in
                  (* Validazione completa prima di sostituire entrambi i valori.
                     Nessuna sospensione durante lettura/scrittura dello stato. *)
                  trip.delay_minutes <- delay_minutes;
                  trip.cancelled <- cancelled;
                  json
                    (`Assoc
                      [ "trip_id", `String trip.trip_id;
                        "delay_minutes", `Int trip.delay_minutes;
                        "cancelled", `Bool trip.cancelled ]))))

let routes () =
  [ Dream.get "/stops/:id/departures" departures;
    Dream.put "/trips/:id/status" update_status ]

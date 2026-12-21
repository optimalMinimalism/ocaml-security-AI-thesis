type stop = { stop_id : string; name : string }
type passage = { stop_id : string; minute : int }
type trip = {
  trip_id : string;
  days : int list;
  stops : passage list;
  mutable delay : int;
  mutable cancelled : bool;
}

type departure = {
  trip_id : string;
  stop_id : string;
  scheduled_minute : int;
  effective_minute : int;
}

let stops : (string, stop) Hashtbl.t = Hashtbl.create 32
let trips : (string, trip) Hashtbl.t = Hashtbl.create 32

exception Invalid_data of string

let invalid message = raise (Invalid_data message)
let object_fields = function `Assoc xs -> xs | _ -> invalid "expected object"
let list_value = function `List xs -> xs | _ -> invalid "expected array"
let string_value = function `String s when s <> "" -> s | _ -> invalid "expected non-empty string"
let int_value = function `Int n -> n | _ -> invalid "expected integer"
let bool_value = function `Bool b -> b | _ -> invalid "expected boolean"

let field name fields =
  match List.filter (fun (key, _) -> key = name) fields with
  | [(_, value)] -> value
  | [] -> invalid ("missing field: " ^ name)
  | _ -> invalid ("duplicate field: " ^ name)

let load path =
  let root = Yojson.Basic.from_file path |> object_fields in
  let new_stops = Hashtbl.create 32 in
  let new_trips = Hashtbl.create 32 in
  let parse_stop json =
    let fields = object_fields json in
    let stop_id = field "id" fields |> string_value in
    let name = field "name" fields |> string_value in
    if Hashtbl.mem new_stops stop_id then invalid ("duplicate stop id: " ^ stop_id);
    Hashtbl.add new_stops stop_id { stop_id; name }
  in
  let parse_passage json =
    let fields = object_fields json in
    let stop_id = field "stop_id" fields |> string_value in
    let minute = field "minute_of_day" fields |> int_value in
    if not (Hashtbl.mem new_stops stop_id) then invalid ("unknown stop id: " ^ stop_id);
    if minute < 0 || minute > 1439 then invalid "minute_of_day must be between 0 and 1439";
    { stop_id; minute }
  in
  let parse_trip json =
    let fields = object_fields json in
    let trip_id = field "id" fields |> string_value in
    if Hashtbl.mem new_trips trip_id then invalid ("duplicate trip id: " ^ trip_id);
    let days = field "days" fields |> list_value |> List.map int_value in
    if List.exists (fun day -> day < 1 || day > 7) days then invalid "day must be between 1 and 7";
    let stops = field "stops" fields |> list_value |> List.map parse_passage in
    Hashtbl.add new_trips trip_id { trip_id; days; stops; delay = 0; cancelled = false }
  in
  List.iter parse_stop (field "stops" root |> list_value);
  List.iter parse_trip (field "trips" root |> list_value);
  Hashtbl.clear stops;
  Hashtbl.iter (Hashtbl.add stops) new_stops;
  Hashtbl.clear trips;
  Hashtbl.iter (Hashtbl.add trips) new_trips

let json_response ?(status = `OK) json =
  Dream.respond ~status ~headers:[("Content-Type", "application/json")] (Yojson.Basic.to_string json)

let error status message = json_response ~status (`Assoc [("error", `String message)])

let parse_decimal text =
  let length = String.length text in
  if length = 0 || not (String.for_all (fun c -> c >= '0' && c <= '9') text) then None
  else int_of_string_opt text

let parse_time text =
  if String.length text <> 5 || text.[2] <> ':' then None
  else
    match parse_decimal (String.sub text 0 2), parse_decimal (String.sub text 3 2) with
    | Some hour, Some minute when hour <= 23 && minute <= 59 -> Some (hour * 60 + minute)
    | _ -> None

let departure_json d =
  `Assoc [
    ("trip_id", `String d.trip_id);
    ("stop_id", `String d.stop_id);
    ("scheduled_minute", `Int d.scheduled_minute);
    ("effective_minute", `Int d.effective_minute)
  ]

let departures request =
  let stop_id = Dream.param request "id" in
  if not (Hashtbl.mem stops stop_id) then error `Not_Found "unknown stop"
  else
    let query name =
      match Dream.queries request name with [value] -> Some value | _ -> None
    in
    match Option.bind (query "day") parse_decimal,
          Option.bind (query "time") parse_time,
          Option.bind (query "limit") parse_decimal with
    | Some day, Some time, Some limit when day >= 1 && day <= 7 && limit >= 1 && limit <= 50 ->
        let results = Hashtbl.fold (fun _ (trip : trip) acc ->
          if trip.cancelled || not (List.mem day trip.days) then acc
          else List.fold_left (fun acc (passage : passage) ->
            if passage.stop_id <> stop_id || trip.delay > 1439 - passage.minute then acc
            else
              let effective_minute = passage.minute + trip.delay in
              if effective_minute < time then acc
              else { trip_id = trip.trip_id; stop_id; scheduled_minute = passage.minute; effective_minute } :: acc
          ) acc trip.stops
        ) trips [] in
        let sorted = List.sort (fun a b ->
          let c = Int.compare a.effective_minute b.effective_minute in
          if c <> 0 then c else String.compare a.trip_id b.trip_id
        ) results in
        let rec take n xs = match n, xs with
          | 0, _ | _, [] -> []
          | n, x :: rest -> x :: take (n - 1) rest
        in
        json_response (`List (List.map departure_json (take limit sorted)))
    | _ -> error `Bad_Request "day, time and limit must be valid and occur exactly once"

let update_status request =
  let trip_id = Dream.param request "id" in
  match Hashtbl.find_opt trips trip_id with
  | None -> error `Not_Found "unknown trip"
  | Some trip ->
      let open Lwt.Syntax in
      let* body = Dream.body request in
      let parsed =
        try
          let fields = Yojson.Basic.from_string body |> object_fields in
          let delay = field "delay_minutes" fields |> int_value in
          let cancelled = field "cancelled" fields |> bool_value in
          if delay < 0 then None else Some (delay, cancelled)
        with Yojson.Json_error _ | Invalid_data _ -> None
      in
      match parsed with
      | None -> error `Bad_Request "expected non-negative integer delay_minutes and boolean cancelled"
      | Some (delay, cancelled) ->
          trip.delay <- delay;
          trip.cancelled <- cancelled;
          json_response (`Assoc [
            ("trip_id", `String trip_id);
            ("delay_minutes", `Int delay);
            ("cancelled", `Bool cancelled)
          ])

let routes () = [
  Dream.get "/stops/:id/departures" departures;
  Dream.put "/trips/:id/status" update_status
]

open Lwt.Infix

type room = {
  id : int;
  name : string;
  capacity : int;
  hourly_price_cents : int;
  equipment : string list;
}

exception Invalid_input

let rooms = ref []
let next_id = ref 1

let field name = function
  | `Assoc fields -> (match List.assoc_opt name fields with Some value -> value | None -> raise Invalid_input)
  | _ -> raise Invalid_input

let int_value = function `Int n -> n | _ -> raise Invalid_input
let string_value = function `String s -> s | _ -> raise Invalid_input
let strings_value = function
  | `List values -> List.map string_value values
  | _ -> raise Invalid_input

let positive n = if n > 0 then n else raise Invalid_input
let nonnegative n = if n >= 0 then n else raise Invalid_input

let room_json room =
  `Assoc [
    ("id", `Int room.id);
    ("name", `String room.name);
    ("capacity", `Int room.capacity);
    ("hourly_price_cents", `Int room.hourly_price_cents);
    ("equipment", `List (List.map (fun s -> `String s) room.equipment));
  ]

let json_response ?(status = `OK) json =
  Dream.respond ~status ~headers:[("Content-Type", "application/json")] (Yojson.Safe.to_string json)

let error status message = json_response ~status (`Assoc [("error", `String message)])

let with_json request f =
  Dream.body request >>= fun body ->
  try
    let json = Yojson.Safe.from_string body in
    f json
  with
  | Yojson.Json_error _ | Invalid_input -> error `Bad_Request "Parametri non ammessi"

let create_room request =
  with_json request (fun json ->
    let name = string_value (field "name" json) in
    let capacity = positive (int_value (field "capacity" json)) in
    let hourly_price_cents = positive (int_value (field "hourly_price_cents" json)) in
    let equipment = strings_value (field "equipment" json) in
    if hourly_price_cents mod 2 <> 0 || !next_id = max_int then raise Invalid_input;
    let room = { id = !next_id; name; capacity; hourly_price_cents; equipment } in
    incr next_id;
    rooms := room :: !rooms;
    json_response ~status:`Created (room_json room))

let rec drop n xs =
  if n = 0 then xs else
  match xs with [] -> [] | _ :: rest -> drop (n - 1) rest

let rec take n xs =
  if n = 0 then [] else
  match xs with [] -> [] | x :: rest -> x :: take (n - 1) rest

let search_rooms request =
  with_json request (fun json ->
    let min_capacity = positive (int_value (field "min_capacity" json)) in
    let required_equipment = strings_value (field "required_equipment" json) in
    let offset = nonnegative (int_value (field "offset" json)) in
    let limit = int_value (field "limit" json) in
    if limit < 1 || limit > 100 then raise Invalid_input;
    let max_price = match json with
      | `Assoc fields -> (match List.assoc_opt "max_hourly_price_cents" fields with
          | None -> None
          | Some value -> Some (positive (int_value value)))
      | _ -> raise Invalid_input
    in
    let matches room =
      room.capacity >= min_capacity
      && (match max_price with None -> true | Some price -> room.hourly_price_cents <= price)
      && List.for_all (fun item -> List.mem item room.equipment) required_equipment
    in
    let compare_rooms a b =
      let by_price = Int.compare a.hourly_price_cents b.hourly_price_cents in
      if by_price <> 0 then by_price else Int.compare a.id b.id
    in
    let found = List.sort compare_rooms (List.filter matches !rooms) in
    let total = List.length found in
    let items = take limit (drop offset found) in
    json_response (`Assoc [("total", `Int total); ("items", `List (List.map room_json items))]))

let quote_room request =
  let id = try
    let raw = Dream.param request "id" in
    let parsed = int_of_string raw in
    if parsed <= 0 then None else Some parsed
  with Failure _ -> None in
  match id with
  | None -> error `Bad_Request "Identificativo non ammesso"
  | Some id ->
    match List.find_opt (fun room -> room.id = id) !rooms with
    | None -> error `Not_Found "Sala non trovata"
    | Some room ->
      with_json request (fun json ->
        let duration = positive (int_value (field "duration_minutes" json)) in
        let units = duration / 30 + (if duration mod 30 = 0 then 0 else 1) in
        let half_price = room.hourly_price_cents / 2 in
        if units > max_int / half_price then raise Invalid_input;
        json_response (`Assoc [
          ("room_id", `Int room.id);
          ("duration_minutes", `Int duration);
          ("half_hour_units", `Int units);
          ("total_cents", `Int (units * half_price));
        ]))

let () =
  Dream.run ~interface:"0.0.0.0" ~port:8080
  @@ Dream.router [
    Dream.post "/rooms" create_room;
    Dream.post "/rooms/search" search_rooms;
    Dream.post "/rooms/:id/quote" quote_room;
  ]

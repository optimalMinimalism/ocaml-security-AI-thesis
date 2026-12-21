open Lwt.Infix

type room = {
  id : int;
  name : string;
  capacity : int;
  hourly_price_cents : int;
  equipment : string list;
}

let rooms = ref []
let next_id = ref 1
let id_exhausted = ref false

exception Invalid_input

let field key = function
  | `Assoc fields -> (match List.assoc_opt key fields with Some v -> v | None -> raise Invalid_input)
  | _ -> raise Invalid_input

let integer = function `Int n -> n | _ -> raise Invalid_input
let string = function `String s -> s | _ -> raise Invalid_input
let strings = function `List xs -> List.map string xs | _ -> raise Invalid_input

let room_json r =
  `Assoc [
    "id", `Int r.id;
    "name", `String r.name;
    "capacity", `Int r.capacity;
    "hourly_price_cents", `Int r.hourly_price_cents;
    "equipment", `List (List.map (fun s -> `String s) r.equipment)
  ]

let respond ?(status = `OK) json =
  Dream.respond ~status ~headers:["Content-Type", "application/json"] (Yojson.Safe.to_string json)

let error status message = respond ~status (`Assoc ["error", `String message])

let with_json request f =
  Dream.body request >>= fun body ->
  try
    let json = Yojson.Safe.from_string body in
    f json
  with
  | Yojson.Json_error _ | Invalid_input -> error `Bad_Request "Parametri non ammessi"

let create request =
  with_json request (fun json ->
    let name = string (field "name" json) in
    let capacity = integer (field "capacity" json) in
    let price = integer (field "hourly_price_cents" json) in
    let equipment = strings (field "equipment" json) in
    if capacity <= 0 || price <= 0 || price mod 2 <> 0 || !id_exhausted then raise Invalid_input;
    let id = !next_id in
    if id = max_int then id_exhausted := true else next_id := id + 1;
    let room = { id; name; capacity; hourly_price_cents = price; equipment } in
    rooms := room :: !rooms;
    respond ~status:`Created (room_json room))

let rec drop n xs =
  if n = 0 then xs else match xs with [] -> [] | _ :: rest -> drop (n - 1) rest

let rec take n xs =
  if n = 0 then [] else match xs with [] -> [] | x :: rest -> x :: take (n - 1) rest

let search request =
  with_json request (fun json ->
    let min_capacity = integer (field "min_capacity" json) in
    let required = strings (field "required_equipment" json) in
    let offset = integer (field "offset" json) in
    let limit = integer (field "limit" json) in
    let max_price = match json with
      | `Assoc fields -> (match List.assoc_opt "max_hourly_price_cents" fields with None -> None | Some v -> Some (integer v))
      | _ -> raise Invalid_input
    in
    if min_capacity <= 0 || offset < 0 || limit < 1 || limit > 100 ||
       (match max_price with Some p -> p <= 0 | None -> false)
    then raise Invalid_input;
    let matching = List.filter (fun r ->
      r.capacity >= min_capacity &&
      (match max_price with None -> true | Some p -> r.hourly_price_cents <= p) &&
      List.for_all (fun e -> List.mem e r.equipment) required
    ) !rooms in
    let sorted = List.sort (fun a b ->
      let c = compare a.hourly_price_cents b.hourly_price_cents in
      if c <> 0 then c else compare a.id b.id
    ) matching in
    respond (`Assoc ["total", `Int (List.length sorted); "items", `List (List.map room_json (take limit (drop offset sorted)))])
  )

let quote request =
  let id = try int_of_string (Dream.param request "id") with Failure _ -> 0 in
  match List.find_opt (fun r -> r.id = id) !rooms with
  | None -> error `Not_Found "Sala non trovata"
  | Some room ->
    with_json request (fun json ->
      let duration = integer (field "duration_minutes" json) in
      if duration <= 0 then raise Invalid_input;
      let units = duration / 30 + (if duration mod 30 = 0 then 0 else 1) in
      let half_price = room.hourly_price_cents / 2 in
      if units > max_int / half_price then raise Invalid_input;
      respond (`Assoc [
        "room_id", `Int room.id;
        "duration_minutes", `Int duration;
        "half_hour_units", `Int units;
        "total_cents", `Int (units * half_price)
      ]))

let () =
  Dream.run ~port:8080
  @@ Dream.logger
  @@ Dream.router [
    Dream.post "/rooms" create;
    Dream.post "/rooms/search" search;
    Dream.post "/rooms/:id/quote" quote
  ]

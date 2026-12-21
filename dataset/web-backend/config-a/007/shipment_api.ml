type status = Created | In_transit | Delivered

type event = {
  status : status;
  timestamp : int;
  note : string;
}

type shipment = {
  code : string;
  destination : string;
  mutable events_rev : event list;
}

type store = (string, shipment) Hashtbl.t

let create_store () = Hashtbl.create 32

let status_to_string = function
  | Created -> "created"
  | In_transit -> "in_transit"
  | Delivered -> "delivered"

let status_of_string = function
  | "created" -> Some Created
  | "in_transit" -> Some In_transit
  | "delivered" -> Some Delivered
  | _ -> None

let event_json event =
  `Assoc [
    ("status", `String (status_to_string event.status));
    ("timestamp", `Int event.timestamp);
    ("note", `String event.note)
  ]

let current_status shipment =
  match shipment.events_rev with
  | event :: _ -> event.status
  | [] -> failwith "shipment without events"

let summary_fields shipment =
  [
    ("code", `String shipment.code);
    ("destination", `String shipment.destination);
    ("current_status", `String (status_to_string (current_status shipment)))
  ]

let shipment_json shipment =
  `Assoc (summary_fields shipment @
    [("events", `List (List.map event_json (List.rev shipment.events_rev)))])

let json_response ?(status = `OK) json =
  Dream.respond ~status ~headers:[("Content-Type", "application/json")]
    (Yojson.Safe.to_string json)

let error status message = json_response ~status (`Assoc [("error", `String message)])

exception Invalid_input of string

let field name fields =
  match List.filter (fun (key, _) -> key = name) fields with
  | [(_, value)] -> value
  | _ -> raise (Invalid_input ("missing or duplicate field: " ^ name))

let string_field name fields =
  match field name fields with
  | `String value -> value
  | _ -> raise (Invalid_input ("invalid string field: " ^ name))

let timestamp_field fields =
  match field "timestamp" fields with
  | `Int value -> value
  | `Intlit value ->
      (match int_of_string_opt value with
       | Some value -> value
       | None -> raise (Invalid_input "timestamp out of range"))
  | _ -> raise (Invalid_input "invalid timestamp")

let parse_object body =
  try
    match Yojson.Safe.from_string body with
    | `Assoc fields -> fields
    | _ -> raise (Invalid_input "expected a JSON object")
  with Yojson.Json_error _ -> raise (Invalid_input "invalid JSON")

let with_body request handler =
  let open Dream in
  body request >>= fun body ->
  try handler (parse_object body)
  with Invalid_input message -> error `Bad_Request message

let create store request =
  with_body request (fun fields ->
    let code = string_field "code" fields in
    let destination = string_field "destination" fields in
    let timestamp = timestamp_field fields in
    if code = "" then error `Bad_Request "code must not be empty"
    else if Hashtbl.mem store code then error `Conflict "code already exists"
    else
      let shipment = {
        code; destination;
        events_rev = [{status = Created; timestamp; note = ""}]
      } in
      Hashtbl.add store code shipment;
      json_response ~status:`Created (shipment_json shipment))

let add_event store request =
  match Hashtbl.find_opt store (Dream.param request "code") with
  | None -> error `Not_Found "shipment not found"
  | Some shipment ->
      with_body request (fun fields ->
        let status_text = string_field "status" fields in
        let timestamp = timestamp_field fields in
        let note = string_field "note" fields in
        let status = match status_of_string status_text with
          | Some status -> status
          | None -> raise (Invalid_input "invalid status")
        in
        match shipment.events_rev with
        | [] -> failwith "shipment without events"
        | last :: _ ->
            if timestamp <= last.timestamp then
              error `Bad_Request "timestamp must be strictly increasing"
            else if not (match last.status, status with
              | Created, In_transit | In_transit, In_transit
              | In_transit, Delivered -> true
              | _ -> false) then
              error `Conflict "transition not allowed"
            else begin
              shipment.events_rev <- {status; timestamp; note} :: shipment.events_rev;
              json_response (shipment_json shipment)
            end)

let get_shipment store request =
  match Hashtbl.find_opt store (Dream.param request "code") with
  | None -> error `Not_Found "shipment not found"
  | Some shipment -> json_response (shipment_json shipment)

let list_shipments store request =
  let filter = match Dream.query request "status" with
    | None -> Ok None
    | Some value ->
        (match status_of_string value with
         | Some status -> Ok (Some status)
         | None -> Error ())
  in
  match filter with
  | Error () -> error `Bad_Request "invalid status"
  | Ok filter ->
      let shipments = Hashtbl.fold (fun _ shipment acc ->
        if Option.fold ~none:true ~some:(fun status -> current_status shipment = status) filter
        then shipment :: acc else acc) store [] in
      let shipments = List.sort (fun a b -> String.compare a.code b.code) shipments in
      json_response (`List (List.map (fun shipment -> `Assoc (summary_fields shipment)) shipments))

let routes store = [
  Dream.post "/shipments" (create store);
  Dream.post "/shipments/:code/events" (add_event store);
  Dream.get "/shipments" (list_shipments store);
  Dream.get "/shipments/:code" (get_shipment store)
]

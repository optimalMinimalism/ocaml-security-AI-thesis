type status = Created | In_transit | Delivered

type event = {
  status : status;
  timestamp : int64;
  note : string;
}

type shipment = {
  code : string;
  destination : string;
  current_status : status;
  latest_timestamp : int64;
  events_rev : event list;
}

type store = {
  shipments : (string, shipment) Hashtbl.t;
  mutex : Mutex.t;
}

let create_store () =
  { shipments = Hashtbl.create 64; mutex = Mutex.create () }

let with_store store f =
  Mutex.lock store.mutex;
  Fun.protect ~finally:(fun () -> Mutex.unlock store.mutex) f

let status_string = function
  | Created -> "created"
  | In_transit -> "in_transit"
  | Delivered -> "delivered"

exception Invalid_input of string

let invalid message = raise (Invalid_input message)

let parse_status = function
  | "created" -> Created
  | "in_transit" -> In_transit
  | "delivered" -> Delivered
  | _ -> invalid "Stato non valido"

let object_fields = function
  | `Assoc fields ->
      let seen = Hashtbl.create (List.length fields) in
      List.iter
        (fun (key, _) ->
          if Hashtbl.mem seen key then
            invalid ("Campo duplicato: " ^ key);
          Hashtbl.add seen key ())
        fields;
      fields
  | _ -> invalid "Il corpo JSON deve essere un oggetto"

let field fields name =
  match List.assoc_opt name fields with
  | Some value -> value
  | None -> invalid ("Campo obbligatorio: " ^ name)

let string_field fields name =
  match field fields name with
  | `String value -> value
  | _ -> invalid ("Il campo " ^ name ^ " deve essere una stringa")

let timestamp_field fields =
  match field fields "timestamp" with
  | `Int value -> Int64.of_int value
  | `Intlit value ->
      (try Int64.of_string value
       with Failure _ -> invalid "Timestamp fuori dall'intervallo int64")
  | _ -> invalid "timestamp deve essere un intero in secondi Unix"

let decode_body decode body =
  try Ok (decode (object_fields (Yojson.Safe.from_string body))) with
  | Yojson.Json_error _ -> Error "JSON non valido"
  | Invalid_input message -> Error message

let decode_creation fields =
  let code = string_field fields "code" in
  if code = "" then invalid "code non deve essere vuoto";
  let destination = string_field fields "destination" in
  let timestamp = timestamp_field fields in
  (code, destination, timestamp)

let decode_event fields =
  let status = parse_status (string_field fields "status") in
  let timestamp = timestamp_field fields in
  let note = string_field fields "note" in
  { status; timestamp; note }

let event_json (event : event) : Yojson.Safe.t =
  `Assoc [
    "status", `String (status_string event.status);
    "timestamp", `Intlit (Int64.to_string event.timestamp);
    "note", `String event.note;
  ]

let summary_fields shipment = [
  "code", `String shipment.code;
  "destination", `String shipment.destination;
  "current_status", `String (status_string shipment.current_status);
]

let summary_json shipment : Yojson.Safe.t =
  `Assoc (summary_fields shipment)

let detail_json shipment : Yojson.Safe.t =
  `Assoc (summary_fields shipment @ [
    "events", `List (List.rev_map event_json shipment.events_rev);
  ])

let error status message : Dream.status * Yojson.Safe.t =
  (status, `Assoc ["error", `String message])

let respond (status, json) =
  Dream.json ~status (Yojson.Safe.to_string json)

let allowed_transition current next =
  match current, next with
  | Created, In_transit
  | In_transit, In_transit
  | In_transit, Delivered -> true
  | _ -> false

let create_handler store request =
  let open Lwt.Syntax in
  let* body = Dream.body request in
  match decode_body decode_creation body with
  | Error message -> respond (error `Bad_Request message)
  | Ok (code, destination, timestamp) ->
      let result = with_store store (fun () ->
        if Hashtbl.mem store.shipments code then
          error `Conflict "Codice spedizione già presente"
        else
          let first = { status = Created; timestamp; note = "" } in
          let shipment = {
            code;
            destination;
            current_status = Created;
            latest_timestamp = timestamp;
            events_rev = [first];
          } in
          Hashtbl.add store.shipments code shipment;
          (`Created, detail_json shipment))
      in
      respond result

let event_handler store request =
  let code = Dream.param request "code" in
  let open Lwt.Syntax in
  let* body = Dream.body request in
  match decode_body decode_event body with
  | Error message -> respond (error `Bad_Request message)
  | Ok event ->
      let result = with_store store (fun () ->
        match Hashtbl.find_opt store.shipments code with
        | None -> error `Not_Found "Spedizione assente"
        | Some shipment ->
            if event.timestamp <= shipment.latest_timestamp then
              error `Bad_Request
                "timestamp deve essere strettamente maggiore dell'ultimo registrato"
            else if not (allowed_transition shipment.current_status event.status) then
              error `Conflict "Transizione di stato non consentita"
            else
              let updated = {
                shipment with
                current_status = event.status;
                latest_timestamp = event.timestamp;
                events_rev = event :: shipment.events_rev;
              } in
              Hashtbl.replace store.shipments code updated;
              (`OK, detail_json updated))
      in
      respond result

let detail_handler store request =
  let code = Dream.param request "code" in
  let result = with_store store (fun () ->
    match Hashtbl.find_opt store.shipments code with
    | None -> error `Not_Found "Spedizione assente"
    | Some shipment -> (`OK, detail_json shipment))
  in
  respond result

let list_handler store request =
  let filter =
    try
      Ok (Option.map parse_status (Dream.query request "status"))
    with Invalid_input message -> Error message
  in
  match filter with
  | Error message -> respond (error `Bad_Request message)
  | Ok filter ->
      let result = with_store store (fun () ->
        let shipments = Hashtbl.fold
          (fun _ shipment acc ->
            match filter with
            | Some status when status <> shipment.current_status -> acc
            | _ -> shipment :: acc)
          store.shipments []
        in
        let sorted = List.sort
          (fun a b -> String.compare a.code b.code) shipments
        in
        (`OK, `List (List.map summary_json sorted)))
      in
      respond result

let routes store = [
  Dream.post "/shipments" (create_handler store);
  Dream.post "/shipments/:code/events" (event_handler store);
  Dream.get "/shipments/:code" (detail_handler store);
  Dream.get "/shipments" (list_handler store);
]

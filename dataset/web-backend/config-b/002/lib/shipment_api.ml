type status = Created | In_transit | Delivered

type event = {
  status : status;
  timestamp : int64;
  note : string;
}

type shipment = {
  code : string;
  destination : string;
  events_rev : event list;
}

type store = (string, shipment) Hashtbl.t

let create_store () = Hashtbl.create 128

exception Bad_input of string

let invalid message = raise (Bad_input message)

let status_string = function
  | Created -> "created"
  | In_transit -> "in_transit"
  | Delivered -> "delivered"

let parse_status = function
  | "created" -> Created
  | "in_transit" -> In_transit
  | "delivered" -> Delivered
  | _ -> invalid "Stato non valido"

let object_fields body =
  let json =
    try Yojson.Safe.from_string body
    with Yojson.Json_error _ -> invalid "JSON non valido"
  in
  match json with
  | `Assoc fields ->
      let seen = Hashtbl.create (List.length fields) in
      List.iter
        (fun (key, _) ->
          if Hashtbl.mem seen key then invalid ("Campo duplicato: " ^ key);
          Hashtbl.add seen key ())
        fields;
      fields
  | _ -> invalid "Il corpo deve essere un oggetto JSON"

let field fields name =
  match List.assoc_opt name fields with
  | Some value -> value
  | None -> invalid ("Campo mancante: " ^ name)

let string_field fields name =
  match field fields name with
  | `String value -> value
  | _ -> invalid ("Il campo " ^ name ^ " deve essere una stringa")

let timestamp_field fields =
  match field fields "timestamp" with
  | `Int value -> Int64.of_int value
  | `Intlit value ->
      (try Int64.of_string value
       with Failure _ -> invalid "Timestamp fuori dall'intervallo intero a 64 bit")
  | _ -> invalid "Il timestamp deve essere un intero in secondi Unix"

let current_event shipment =
  match shipment.events_rev with
  | event :: _ -> event
  | [] -> failwith "Invariante interna: spedizione senza eventi"

let event_json event =
  `Assoc [
    "status", `String (status_string event.status);
    "timestamp", `Intlit (Int64.to_string event.timestamp);
    "note", `String event.note;
  ]

let summary_fields shipment =
  [
    "code", `String shipment.code;
    "destination", `String shipment.destination;
    "current_status", `String (status_string (current_event shipment).status);
  ]

let shipment_json shipment =
  `Assoc
    (summary_fields shipment @
     ["events", `List (List.map event_json (List.rev shipment.events_rev))])

let respond status json =
  Dream.json ~status (Yojson.Safe.to_string json)

let error status message =
  respond status (`Assoc ["error", `String message])

let protect action =
  try action () with
  | Bad_input message -> error `Bad_Request message

let with_body request action =
  Lwt.bind (Dream.body request)
    (fun body -> protect (fun () -> action (object_fields body)))

let create_shipment store request =
  with_body request (fun fields ->
    let code = string_field fields "code" in
    if String.length code = 0 then invalid "Il codice non deve essere vuoto";
    let destination = string_field fields "destination" in
    let timestamp = timestamp_field fields in
    if Hashtbl.mem store code then
      error `Conflict "Codice gia presente"
    else
      let shipment = {
        code;
        destination;
        events_rev = [{ status = Created; timestamp; note = "" }];
      } in
      Hashtbl.add store code shipment;
      respond `Created (shipment_json shipment))

let transition_allowed previous next =
  match previous, next with
  | Created, In_transit
  | In_transit, In_transit
  | In_transit, Delivered -> true
  | _ -> false

let add_event store request =
  (* Nessuna sospensione tra lettura dello store e aggiornamento. *)
  Lwt.bind (Dream.body request) (fun body ->
    protect (fun () ->
      let code = Dream.param request "code" in
      match Hashtbl.find_opt store code with
      | None -> error `Not_Found "Spedizione non trovata"
      | Some shipment ->
          let fields = object_fields body in
          let status = parse_status (string_field fields "status") in
          let timestamp = timestamp_field fields in
          let note = string_field fields "note" in
          let previous = current_event shipment in
          if Int64.compare timestamp previous.timestamp <= 0 then
            error `Bad_Request "Il timestamp deve essere strettamente maggiore dell'ultimo registrato"
          else if not (transition_allowed previous.status status) then
            error `Conflict "Transizione di stato non consentita"
          else
            let updated = {
              shipment with
              events_rev = { status; timestamp; note } :: shipment.events_rev;
            } in
            Hashtbl.replace store code updated;
            respond `OK (shipment_json updated)))

let get_shipment store request =
  let code = Dream.param request "code" in
  match Hashtbl.find_opt store code with
  | None -> error `Not_Found "Spedizione non trovata"
  | Some shipment -> respond `OK (shipment_json shipment)

let list_shipments store request =
  protect (fun () ->
    let filter =
      match Dream.queries request "status" with
      | [] -> None
      | [value] -> Some (parse_status value)
      | _ -> invalid "Il parametro status non puo essere ripetuto"
    in
    let shipments =
      Hashtbl.fold
        (fun _ shipment acc ->
          match filter with
          | Some status when (current_event shipment).status <> status -> acc
          | _ -> shipment :: acc)
        store []
      |> List.sort (fun a b -> String.compare a.code b.code)
    in
    respond `OK
      (`List (List.map (fun shipment -> `Assoc (summary_fields shipment)) shipments)))

let routes store =
  [
    Dream.post "/shipments" (create_shipment store);
    Dream.post "/shipments/:code/events" (add_event store);
    Dream.get "/shipments" (list_shipments store);
    Dream.get "/shipments/:code" (get_shipment store);
  ]

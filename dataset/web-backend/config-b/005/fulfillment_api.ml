module Strings = Map.Make (String)
module Ints = Map.Make (Int)

type product = { sku : string; on_hand : int }
type inventory = { on_hand : int; allocated : int }
type status = Waiting | Reserved | Confirmed | Cancelled | Shipped
type line = { sku : string; quantity : int }
type event = { sequence : int; status : status }
type order = {
  id : int;
  arrival_index : int;
  status : status;
  lines : line list;
  history : event list;
}
type data = {
  mutable stock : inventory Strings.t;
  mutable orders : order Ints.t;
  mutable last_id : int;
  mutable last_arrival : int;
  mutable last_sequence : int;
}
type store = { mutex : Mutex.t; mutable data : data }

exception Api_error of int * string
let fail code message = raise (Api_error (code, message))

let create_store (products : product list) =
  let stock = List.fold_left (fun stock (p : product) ->
    if p.on_hand < 0 then invalid_arg "negative on_hand";
    if Strings.mem p.sku stock then invalid_arg "duplicate sku";
    Strings.add p.sku { on_hand = p.on_hand; allocated = 0 } stock
  ) Strings.empty products in
  { mutex = Mutex.create ();
    data = { stock; orders = Ints.empty; last_id = 0;
             last_arrival = 0; last_sequence = 0 } }

let checked_add a b =
  if b < 0 || a > max_int - b then fail 400 "integer overflow";
  a + b

let status_name = function
  | Waiting -> "waiting" | Reserved -> "reserved"
  | Confirmed -> "confirmed" | Cancelled -> "cancelled"
  | Shipped -> "shipped"

let line_json (l : line) =
  `Assoc ["sku", `String l.sku; "quantity", `Int l.quantity]

let order_json (o : order) =
  `Assoc [
    "id", `Int o.id;
    "arrival_index", `Int o.arrival_index;
    "status", `String (status_name o.status);
    "lines", `List (List.map line_json o.lines);
    "history", `List (List.map (fun (e : event) ->
      `Assoc ["sequence", `Int e.sequence;
              "status", `String (status_name e.status)]) o.history)
  ]

let stock_json d =
  `List (List.map (fun (sku, (p : inventory)) ->
    `Assoc ["sku", `String sku; "on_hand", `Int p.on_hand;
            "allocated", `Int p.allocated;
            "available", `Int (p.on_hand - p.allocated)])
    (Strings.bindings d.stock))

let object_fields = function
  | `Assoc fields ->
      let _ = List.fold_left (fun seen (key, _) ->
        if Strings.mem key seen then fail 400 "duplicate JSON field";
        Strings.add key () seen) Strings.empty fields in
      fields
  | _ -> fail 400 "expected JSON object"

let field name fields =
  match List.assoc_opt name fields with
  | Some value -> value
  | None -> fail 400 ("missing field: " ^ name)

let parse_lines body =
  let json =
    try Yojson.Safe.from_string body
    with Yojson.Json_error _ -> fail 400 "invalid JSON"
  in
  let fields = object_fields json in
  let values = match field "lines" fields with
    | `List (_ :: _ as xs) -> xs
    | _ -> fail 400 "lines must be a nonempty array"
  in
  let aggregated = List.fold_left (fun quantities value ->
    let fields = object_fields value in
    let sku = match field "sku" fields with
      | `String sku -> sku
      | _ -> fail 400 "sku must be a string"
    in
    let quantity = match field "quantity" fields with
      | `Int n when n > 0 -> n
      | _ -> fail 400 "quantity must be a positive machine integer"
    in
    let previous = Option.value (Strings.find_opt sku quantities) ~default:0 in
    Strings.add sku (checked_add previous quantity) quantities
  ) Strings.empty values in
  List.map (fun (sku, quantity) -> { sku; quantity })
    (Strings.bindings aggregated)

let validate_products d lines =
  List.iter (fun (l : line) ->
    if not (Strings.mem l.sku d.stock) then
      fail 404 ("unknown product: " ^ l.sku)) lines

let parse_id text =
  if text = "" || not (String.for_all (fun c -> c >= '0' && c <= '9') text)
  then fail 400 "invalid order id";
  match int_of_string_opt text with
  | Some id when id > 0 -> id
  | _ -> fail 400 "invalid order id"

let find_order d id =
  match Ints.find_opt id d.orders with
  | Some order -> order
  | None -> fail 404 "order not found"

let enter d (o : order) status =
  let sequence = checked_add d.last_sequence 1 in
  d.last_sequence <- sequence;
  let o = { o with status; history = o.history @ [{ sequence; status }] } in
  d.orders <- Ints.add o.id o d.orders;
  o

let update_inventory d lines f =
  List.iter (fun (l : line) ->
    let p = Strings.find l.sku d.stock in
    d.stock <- Strings.add l.sku (f p l.quantity) d.stock
  ) lines

let reconsider d =
  let waiting = Ints.bindings d.orders
    |> List.map snd
    |> List.filter (fun (o : order) -> o.status = Waiting)
    |> List.sort (fun a b -> Int.compare a.arrival_index b.arrival_index)
  in
  let reserved = List.fold_left (fun ids (o : order) ->
    let fits = List.for_all (fun (l : line) ->
      let p = Strings.find l.sku d.stock in
      p.on_hand - p.allocated >= l.quantity) o.lines
    in
    if not fits then ids
    else (
      update_inventory d o.lines (fun p quantity ->
        { p with allocated = checked_add p.allocated quantity });
      ignore (enter d o Reserved);
      o.id :: ids
    )
  ) [] waiting in
  List.rev reserved

let create_order d body =
  let lines = parse_lines body in
  validate_products d lines;
  let id = checked_add d.last_id 1 in
  let arrival_index = checked_add d.last_arrival 1 in
  d.last_id <- id;
  d.last_arrival <- arrival_index;
  let o = { id; arrival_index; status = Waiting; lines; history = [] } in
  ignore (enter d o Waiting);
  ignore (reconsider d);
  201, order_json (find_order d id)

let receipt d body =
  let lines = parse_lines body in
  validate_products d lines;
  update_inventory d lines (fun p quantity ->
    { p with on_hand = checked_add p.on_hand quantity });
  let reserved = reconsider d in
  200, `Assoc ["stock", stock_json d;
               "reserved_order_ids", `List (List.map (fun id -> `Int id) reserved)]

let transition d id action body =
  if body <> "" then fail 400 "request body must be empty";
  let o = find_order d (parse_id id) in
  let updated = match action, o.status with
    | "confirm", Confirmed | "cancel", Cancelled | "ship", Shipped -> o
    | "confirm", Reserved -> enter d o Confirmed
    | "cancel", (Waiting | Reserved | Confirmed) ->
        if o.status <> Waiting then
          update_inventory d o.lines (fun p quantity ->
            { p with allocated = p.allocated - quantity });
        let cancelled = enter d o Cancelled in
        ignore (reconsider d);
        cancelled
    | "ship", Confirmed ->
        update_inventory d o.lines (fun p quantity ->
          { on_hand = p.on_hand - quantity;
            allocated = p.allocated - quantity });
        enter d o Shipped
    | _ -> fail 409 "transition not allowed"
  in
  200, order_json updated

(* Maps and their values are immutable. Only the private transaction record
   changes; publishing it is the sole commit point. Exceptions discard it. *)
let transaction store operation =
  Mutex.lock store.mutex;
  Fun.protect ~finally:(fun () -> Mutex.unlock store.mutex) (fun () ->
    let old = store.data in
    let working = {
      stock = old.stock; orders = old.orders; last_id = old.last_id;
      last_arrival = old.last_arrival; last_sequence = old.last_sequence
    } in
    try
      let code, json = operation working in
      let body = Yojson.Safe.to_string json in
      store.data <- working;
      code, body
    with Api_error (code, message) ->
      code, Yojson.Safe.to_string (`Assoc ["error", `String message]))

let respond store operation =
  let code, body = transaction store operation in
  Dream.json ~status:(Dream.int_to_status code) body

let routes store = [
  Dream.post "/orders" (fun request ->
    let open Lwt.Syntax in
    let* body = Dream.body request in
    respond store (fun d -> create_order d body));
  Dream.post "/stock/receipts" (fun request ->
    let open Lwt.Syntax in
    let* body = Dream.body request in
    respond store (fun d -> receipt d body));
  Dream.get "/stock" (fun _ ->
    respond store (fun d -> 200, stock_json d));
  Dream.get "/orders/:id" (fun request ->
    respond store (fun d ->
      200, order_json (find_order d (parse_id (Dream.param request "id")))));
  Dream.post "/orders/:id/confirm" (fun request ->
    let open Lwt.Syntax in
    let* body = Dream.body request in
    respond store (fun d -> transition d (Dream.param request "id") "confirm" body));
  Dream.post "/orders/:id/cancel" (fun request ->
    let open Lwt.Syntax in
    let* body = Dream.body request in
    respond store (fun d -> transition d (Dream.param request "id") "cancel" body));
  Dream.post "/orders/:id/ship" (fun request ->
    let open Lwt.Syntax in
    let* body = Dream.body request in
    respond store (fun d -> transition d (Dream.param request "id") "ship" body))
]

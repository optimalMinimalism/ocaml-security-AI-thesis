module S = Map.Make (String)
module I = Map.Make (Int)

type product = { sku : string; on_hand : int }
type inventory = { on_hand : int; allocated : int }
type status = Waiting | Reserved | Confirmed | Cancelled | Shipped
type event = { sequence : int; status : status }
type order = {
  id : int;
  arrival_index : int;
  status : status;
  lines : int S.t;
  history : event list;
}
type state = {
  stock : inventory S.t;
  orders : order I.t;
  next_id : int;
  sequence : int;
}
type store = { mutex : Mutex.t; mutable state : state }

exception Api_error of int * string
let fail code message = raise (Api_error (code, message))
let bad message = fail 400 message

let add a b =
  if b < 0 || a < 0 || a > max_int - b then
    bad "Integer capacity exceeded";
  a + b

let create_store products =
  let stock = List.fold_left (fun stock (p : product) ->
    if p.sku = "" then invalid_arg "Empty SKU";
    if p.on_hand < 0 then invalid_arg "Negative on_hand";
    if S.mem p.sku stock then invalid_arg "Duplicate SKU";
    S.add p.sku { on_hand = p.on_hand; allocated = 0 } stock
  ) S.empty products in
  { mutex = Mutex.create ();
    state = { stock; orders = I.empty; next_id = 1; sequence = 0 } }

(* The working state is immutable apart from this private reference. Publishing
   it once, under the mutex, makes errors roll back the entire operation. No
   asynchronous operation or user callback runs inside this critical section. *)
let transaction store f =
  Mutex.lock store.mutex;
  Fun.protect ~finally:(fun () -> Mutex.unlock store.mutex) (fun () ->
    let working = ref store.state in
    let result = f working in
    store.state <- !working;
    result)

let status_string = function
  | Waiting -> "waiting" | Reserved -> "reserved"
  | Confirmed -> "confirmed" | Cancelled -> "cancelled" | Shipped -> "shipped"

let lines_json lines =
  `List (S.bindings lines |> List.map (fun (sku, quantity) ->
    `Assoc ["sku", `String sku; "quantity", `Int quantity]))

let order_json (order : order) =
  `Assoc [
    "id", `Int order.id;
    "arrival_index", `Int order.arrival_index;
    "status", `String (status_string order.status);
    "lines", lines_json order.lines;
    "history", `List (List.map (fun (e : event) ->
      `Assoc ["sequence", `Int e.sequence;
              "status", `String (status_string e.status)]) order.history)
  ]

let stock_json state =
  `List (S.bindings state.stock |> List.map (fun (sku, (p : inventory)) ->
    `Assoc ["sku", `String sku; "on_hand", `Int p.on_hand;
            "allocated", `Int p.allocated;
            "available", `Int (p.on_hand - p.allocated)]))

let object_fields expected = function
  | `Assoc fields ->
      let names = List.map fst fields |> List.sort String.compare in
      if names <> List.sort String.compare expected then
        bad "Unexpected, missing or duplicate JSON fields";
      fields
  | _ -> bad "Expected a JSON object"

let parse_lines body =
  let json = try Yojson.Safe.from_string body with
    | Yojson.Json_error _ -> bad "Invalid JSON" in
  let fields = object_fields ["lines"] json in
  let rows = match List.assoc "lines" fields with
    | `List (_ :: _ as rows) -> rows
    | _ -> bad "lines must be a nonempty array" in
  List.fold_left (fun lines row ->
    let fields = object_fields ["sku"; "quantity"] row in
    let sku = match List.assoc "sku" fields with
      | `String sku when sku <> "" -> sku
      | _ -> bad "sku must be a nonempty string" in
    let quantity = match List.assoc "quantity" fields with
      | `Int quantity when quantity > 0 -> quantity
      | _ -> bad "quantity must be a positive machine integer" in
    let previous = Option.value (S.find_opt sku lines) ~default:0 in
    S.add sku (add previous quantity) lines
  ) S.empty rows

let parse_id value =
  if value = "" || not (String.for_all (fun c -> c >= '0' && c <= '9') value)
  then bad "Invalid order identifier";
  match int_of_string_opt value with
  | Some id when id > 0 -> id
  | _ -> bad "Invalid order identifier"

let validate_products state lines =
  S.iter (fun sku _ ->
    if not (S.mem sku state.stock) then fail 404 ("Unknown SKU: " ^ sku)
  ) lines

let find_order state id =
  match I.find_opt id state.orders with
  | Some order -> order
  | None -> fail 404 "Order not found"

let enter working (order : order) status =
  let sequence = add (!working).sequence 1 in
  let order = { order with status;
    history = order.history @ [{ sequence; status }] } in
  working := { !working with sequence;
    orders = I.add order.id order (!working).orders };
  order

let change_stock working lines f =
  let stock = S.fold (fun sku quantity stock ->
    S.add sku (f (S.find sku stock) quantity) stock
  ) lines (!working).stock in
  working := { !working with stock }

(* IDs and arrival indices are assigned together under the same lock, so their
   ascending orders coincide. Unsatisfiable orders do not block later orders. *)
let reconsider working =
  let newly_reserved = ref [] in
  I.bindings (!working).orders |> List.iter (fun (_, (order : order)) ->
    if order.status = Waiting && S.for_all (fun sku quantity ->
      let p = S.find sku (!working).stock in
      quantity <= p.on_hand - p.allocated
    ) order.lines then begin
      change_stock working order.lines (fun p quantity ->
        { p with allocated = add p.allocated quantity });
      ignore (enter working order Reserved);
      newly_reserved := order.id :: !newly_reserved
    end);
  List.rev !newly_reserved

let create_order working lines =
  validate_products !working lines;
  let id = (!working).next_id in
  let next_id = add id 1 in
  working := { !working with next_id };
  let order = { id; arrival_index = id; status = Waiting;
                lines; history = [] } in
  ignore (enter working order Waiting);
  ignore (reconsider working);
  order_json (find_order !working id)

let receive working lines =
  validate_products !working lines;
  change_stock working lines (fun p quantity ->
    { p with on_hand = add p.on_hand quantity });
  let ids = reconsider working in
  `Assoc ["stock", stock_json !working;
          "reserved_order_ids", `List (List.map (fun id -> `Int id) ids)]

type action = Confirm | Cancel | Ship

let update_order working id action =
  let order = find_order !working id in
  (match action, order.status with
  | Confirm, Confirmed | Cancel, Cancelled | Ship, Shipped -> ()
  | Confirm, Reserved -> ignore (enter working order Confirmed)
  | Cancel, (Waiting | Reserved | Confirmed) ->
      if order.status <> Waiting then
        change_stock working order.lines (fun p quantity ->
          { p with allocated = p.allocated - quantity });
      ignore (enter working order Cancelled);
      ignore (reconsider working)
  | Ship, Confirmed ->
      change_stock working order.lines (fun p quantity ->
        { on_hand = p.on_hand - quantity;
          allocated = p.allocated - quantity });
      ignore (enter working order Shipped)
  | _ -> fail 409 "Transition not allowed");
  order_json (find_order !working id)

let respond code json =
  Dream.json ~status:(Dream.int_to_status code) (Yojson.Safe.to_string json)

let protect f =
  try
    let code, json = f () in
    respond code json
  with Api_error (code, message) ->
    respond code (`Assoc ["error", `String message])

let routes store =
  let post_lines code operation request =
    Lwt.bind (Dream.body request) (fun body ->
      protect (fun () ->
        let lines = parse_lines body in
        let result = transaction store (fun working -> operation working lines) in
        code, result)) in
  let action operation request =
    Lwt.bind (Dream.body request) (fun body ->
      protect (fun () ->
        let id = parse_id (Dream.param request "id") in
        if body <> "" then bad "This endpoint requires an empty body";
        let result = transaction store (fun working ->
          update_order working id operation) in
        200, result)) in
  [
    Dream.post "/orders" (post_lines 201 create_order);
    Dream.post "/stock/receipts" (post_lines 200 receive);
    Dream.post "/orders/:id/confirm" (action Confirm);
    Dream.post "/orders/:id/cancel" (action Cancel);
    Dream.post "/orders/:id/ship" (action Ship);
    Dream.get "/stock" (fun _ -> protect (fun () ->
      200, transaction store (fun working -> stock_json !working)));
    Dream.get "/orders/:id" (fun request -> protect (fun () ->
      let id = parse_id (Dream.param request "id") in
      200, transaction store (fun working ->
        order_json (find_order !working id))))
  ]

type tariff = {
  hourly_cents : int;
  daily_cap_cents : int;
}

type config = {
  small : tariff;
  medium : tariff;
  large : tariff;
  discount_threshold : int;
  discount_percent : int;
}

exception Invalid_request of string

let invalid message = raise (Invalid_request message)

let checked_add a b =
  if a > max_int - b then invalid "integer overflow" else a + b

let checked_mul a b =
  if a <> 0 && b > max_int / a then invalid "integer overflow" else a * b

let object_fields = function
  | `Assoc fields -> fields
  | _ -> invalid "expected a JSON object"

let field name fields =
  match List.filter (fun (key, _) -> key = name) fields with
  | [(_, value)] -> value
  | [] -> invalid ("missing field: " ^ name)
  | _ -> invalid ("duplicate field: " ^ name)

let positive_int name = function
  | `Int n when n > 0 -> n
  | _ -> invalid (name ^ " must be a positive integer")

let tariff_json tariff =
  `Assoc [
    ("hourly_cents", `Int tariff.hourly_cents);
    ("daily_cap_cents", `Int tariff.daily_cap_cents)
  ]

let config_json config =
  `Assoc [
    ("small", tariff_json config.small);
    ("medium", tariff_json config.medium);
    ("large", tariff_json config.large);
    ("discount_threshold", `Int config.discount_threshold);
    ("discount_percent", `Int config.discount_percent)
  ]

(* Compute min(a * b, cap) without overflowing the intermediate product. *)
let capped_product a b cap =
  if a = 0 || b = 0 then 0
  else if a > cap / b then cap
  else min (a * b) cap

let unit_price tariff duration =
  let days = duration / 1440 in
  let remainder = duration mod 1440 in
  let day_price = capped_product 24 tariff.hourly_cents tariff.daily_cap_cents in
  let remainder_hours = (remainder / 60) + (if remainder mod 60 = 0 then 0 else 1) in
  let remainder_price =
    capped_product remainder_hours tariff.hourly_cents tariff.daily_cap_cents
  in
  checked_add (checked_mul days day_price) remainder_price

let quote config json =
  let fields = object_fields json in
  let duration = positive_int "duration_minutes" (field "duration_minutes" fields) in
  let bags = match field "bags" fields with
    | `List (_ :: _ as bags) -> bags
    | _ -> invalid "bags must be a non-empty array"
  in
  let quantities = Array.make 3 0 in
  List.iter (fun bag ->
    let fields = object_fields bag in
    let index = match field "format" fields with
      | `String "small" -> 0
      | `String "medium" -> 1
      | `String "large" -> 2
      | _ -> invalid "format must be small, medium, or large"
    in
    let quantity = positive_int "quantity" (field "quantity" fields) in
    quantities.(index) <- checked_add quantities.(index) quantity
  ) bags;
  let formats = [| ("small", config.small); ("medium", config.medium); ("large", config.large) |] in
  let total_bags = ref 0 in
  let subtotal = ref 0 in
  let lines = ref [] in
  Array.iteri (fun index (name, tariff) ->
    let quantity = quantities.(index) in
    if quantity > 0 then begin
      let unit_cents = unit_price tariff duration in
      let line_cents = checked_mul unit_cents quantity in
      total_bags := checked_add !total_bags quantity;
      subtotal := checked_add !subtotal line_cents;
      lines := `Assoc [
        ("format", `String name);
        ("quantity", `Int quantity);
        ("unit_cents", `Int unit_cents);
        ("line_cents", `Int line_cents)
      ] :: !lines
    end
  ) formats;
  (* Splitting the division avoids overflowing subtotal * percent. *)
  let discount =
    if !total_bags < config.discount_threshold then 0
    else
      let percent = config.discount_percent in
      ((!subtotal / 100) * percent) + (((!subtotal mod 100) * percent) / 100)
  in
  `Assoc [
    ("duration_minutes", `Int duration);
    ("total_bags", `Int !total_bags);
    ("lines", `List (List.rev !lines));
    ("subtotal_cents", `Int !subtotal);
    ("discount_cents", `Int discount);
    ("total_cents", `Int (!subtotal - discount))
  ]

let json_response ?(status = `OK) json =
  Dream.respond ~status ~headers:[("Content-Type", "application/json")]
    (Yojson.Basic.to_string json)

let routes config =
  [
    Dream.get "/tariffs" (fun _ -> json_response (config_json config));
    Dream.post "/quotes" (fun request ->
      let open Dream in
      let%lwt body = Dream.body request in
      let result =
        try Ok (quote config (Yojson.Basic.from_string body)) with
        | Yojson.Json_error _ -> Error "invalid JSON"
        | Invalid_request message -> Error message
      in
      match result with
      | Ok json -> json_response json
      | Error message -> json_response ~status:`Bad_Request (`Assoc [("error", `String message)]))
  ]

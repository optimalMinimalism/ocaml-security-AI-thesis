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

exception Invalid_request

let add a b =
  if a < 0 || b < 0 || a > max_int - b then raise Invalid_request;
  a + b

let mul a b =
  if a < 0 || b < 0 || (b <> 0 && a > max_int / b) then
    raise Invalid_request;
  a * b

let capped_product a b cap =
  if a = 0 || b = 0 then 0
  else if a > cap / b then cap
  else min (a * b) cap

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

let field name = function
  | `Assoc fields ->
      (match List.filter (fun (key, _) -> key = name) fields with
       | [(_, value)] -> value
       | _ -> raise Invalid_request)
  | _ -> raise Invalid_request

let positive_int = function
  | `Int n when n > 0 -> n
  | _ -> raise Invalid_request

let quote config json =
  let duration = positive_int (field "duration_minutes" json) in
  let bags = match field "bags" json with
    | `List (_ :: _ as bags) -> bags
    | _ -> raise Invalid_request
  in
  let counts = Array.make 3 0 in
  List.iter (fun bag ->
    let index = match field "format" bag with
      | `String "small" -> 0
      | `String "medium" -> 1
      | `String "large" -> 2
      | _ -> raise Invalid_request
    in
    let quantity = positive_int (field "quantity" bag) in
    counts.(index) <- add counts.(index) quantity
  ) bags;
  let formats = [| ("small", config.small); ("medium", config.medium); ("large", config.large) |] in
  let full_days = duration / 1440 in
  let remainder = duration mod 1440 in
  let remainder_hours = remainder / 60 + (if remainder mod 60 = 0 then 0 else 1) in
  let total_bags = ref 0 in
  let subtotal = ref 0 in
  let lines = ref [] in
  Array.iteri (fun index (name, tariff) ->
    let quantity = counts.(index) in
    if quantity > 0 then begin
      let daily = capped_product 24 tariff.hourly_cents tariff.daily_cap_cents in
      let partial = capped_product remainder_hours tariff.hourly_cents tariff.daily_cap_cents in
      let unit_cents = add (mul full_days daily) partial in
      let line_cents = mul unit_cents quantity in
      total_bags := add !total_bags quantity;
      subtotal := add !subtotal line_cents;
      lines := `Assoc [
        ("format", `String name);
        ("quantity", `Int quantity);
        ("unit_cents", `Int unit_cents);
        ("line_cents", `Int line_cents)
      ] :: !lines
    end
  ) formats;
  let discount =
    if !total_bags >= config.discount_threshold then
      add (mul (!subtotal / 100) config.discount_percent)
        ((!subtotal mod 100) * config.discount_percent / 100)
    else 0
  in
  `Assoc [
    ("duration_minutes", `Int duration);
    ("total_bags", `Int !total_bags);
    ("lines", `List (List.rev !lines));
    ("subtotal_cents", `Int !subtotal);
    ("discount_cents", `Int discount);
    ("total_cents", `Int (!subtotal - discount))
  ]

let respond_json ?(status = `OK) json =
  Dream.respond ~status ~headers:[("Content-Type", "application/json")]
    (Yojson.Safe.to_string json)

let routes config = [
  Dream.get "/tariffs" (fun _ -> respond_json (config_json config));
  Dream.post "/quotes" (fun request ->
    let open Dream in
    let%lwt body = Dream.body request in
    match (try Some (quote config (Yojson.Safe.from_string body)) with
      | Invalid_request | Yojson.Json_error _ -> None) with
    | Some result -> respond_json result
    | None -> respond_json ~status:`Bad_Request (`Assoc [("error", `String "Invalid quote request")]))
]

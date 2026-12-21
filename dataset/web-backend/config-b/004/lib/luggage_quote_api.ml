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
  if a > max_int - b then invalid "Valore numerico troppo grande";
  a + b

let checked_mul a b =
  if a <> 0 && b > max_int / a then
    invalid "Valore numerico troppo grande";
  a * b

let object_fields = function
  | `Assoc fields ->
      let rec check seen = function
        | [] -> ()
        | (key, _) :: rest ->
            if List.mem key seen then
              invalid ("Campo duplicato: " ^ key);
            check (key :: seen) rest
      in
      check [] fields;
      fields
  | _ -> invalid "Atteso un oggetto JSON"

let field name fields =
  match List.assoc_opt name fields with
  | Some value -> value
  | None -> invalid ("Campo mancante: " ^ name)

let positive_int name fields =
  match field name fields with
  | `Int n when n > 0 -> n
  | _ -> invalid (name ^ " deve essere un intero positivo")

let format_index fields =
  match field "format" fields with
  | `String "small" -> 0
  | `String "medium" -> 1
  | `String "large" -> 2
  | _ -> invalid "format deve essere small, medium o large"

(* Calcola min(n * hourly, cap) senza overflow intermedio. *)
let capped_hours n tariff =
  if n > tariff.daily_cap_cents / tariff.hourly_cents then
    tariff.daily_cap_cents
  else
    min (n * tariff.hourly_cents) tariff.daily_cap_cents

let unit_price duration tariff =
  let days = duration / 1440 in
  let remaining = duration mod 1440 in
  let hours = remaining / 60 + (if remaining mod 60 = 0 then 0 else 1) in
  checked_add
    (checked_mul days (capped_hours 24 tariff))
    (capped_hours hours tariff)

let quote config json =
  let fields = object_fields json in
  let duration = positive_int "duration_minutes" fields in
  let bags =
    match field "bags" fields with
    | `List (_ :: _ as bags) -> bags
    | _ -> invalid "bags deve essere un array non vuoto"
  in
  let quantities = Array.make 3 0 in
  let total_bags =
    List.fold_left
      (fun total bag ->
        let fields = object_fields bag in
        let index = format_index fields in
        let quantity = positive_int "quantity" fields in
        quantities.(index) <- checked_add quantities.(index) quantity;
        checked_add total quantity)
      0 bags
  in
  let formats = [|
    ("small", config.small);
    ("medium", config.medium);
    ("large", config.large);
  |] in
  let lines = ref [] in
  let subtotal = ref 0 in
  Array.iteri
    (fun index (name, tariff) ->
      let quantity = quantities.(index) in
      if quantity > 0 then begin
        let unit_cents = unit_price duration tariff in
        let line_cents = checked_mul quantity unit_cents in
        subtotal := checked_add !subtotal line_cents;
        lines := `Assoc [
          "format", `String name;
          "quantity", `Int quantity;
          "unit_cents", `Int unit_cents;
          "line_cents", `Int line_cents;
        ] :: !lines
      end)
    formats;
  (* Scomposizione equivalente a floor(subtotal * percent / 100),
     senza moltiplicare prima l'intero subtotale. *)
  let discount =
    if total_bags >= config.discount_threshold then
      (!subtotal / 100 * config.discount_percent)
      + (!subtotal mod 100 * config.discount_percent / 100)
    else 0
  in
  `Assoc [
    "duration_minutes", `Int duration;
    "total_bags", `Int total_bags;
    "lines", `List (List.rev !lines);
    "subtotal_cents", `Int !subtotal;
    "discount_cents", `Int discount;
    "total_cents", `Int (!subtotal - discount);
  ]

let tariff_json tariff =
  `Assoc [
    "hourly_cents", `Int tariff.hourly_cents;
    "daily_cap_cents", `Int tariff.daily_cap_cents;
  ]

let config_json config =
  `Assoc [
    "small", tariff_json config.small;
    "medium", tariff_json config.medium;
    "large", tariff_json config.large;
    "discount_threshold", `Int config.discount_threshold;
    "discount_percent", `Int config.discount_percent;
  ]

let json_response ?(status = `OK) json =
  Dream.json ~status (Yojson.Basic.to_string json)

let quote_handler config request =
  Lwt.bind (Dream.body request) (fun body ->
    let result =
      try Ok (quote config (Yojson.Basic.from_string body)) with
      | Invalid_request message -> Error message
      | Yojson.Json_error _ -> Error "JSON non valido o intero fuori intervallo"
    in
    match result with
    | Ok json -> json_response json
    | Error message ->
        json_response ~status:`Bad_Request
          (`Assoc ["error", `String message]))

let routes config = [
  Dream.post "/quotes" (quote_handler config);
  Dream.get "/tariffs" (fun _ -> json_response (config_json config));
]

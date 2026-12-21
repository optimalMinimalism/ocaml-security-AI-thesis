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

exception Invalid_quote of string

let invalid message = raise (Invalid_quote message)

(* Tutti gli operandi di queste funzioni sono non negativi. *)
let add a b =
  if a > max_int - b then
    invalid "Valore numerico fuori dall'intervallo supportato";
  a + b

let multiply a b =
  if b <> 0 && a > max_int / b then
    invalid "Valore numerico fuori dall'intervallo supportato";
  a * b

let object_fields = function
  | `Assoc fields ->
      let seen = Hashtbl.create (List.length fields) in
      List.iter
        (fun (key, _) ->
          if Hashtbl.mem seen key then invalid ("Campo duplicato: " ^ key);
          Hashtbl.add seen key ())
        fields;
      fields
  | _ -> invalid "Atteso un oggetto JSON"

let required name fields =
  match List.assoc_opt name fields with
  | Some value -> value
  | None -> invalid ("Campo mancante: " ^ name)

let positive_integer name = function
  | `Int n when n > 0 -> n
  | _ -> invalid (name ^ " deve essere un intero positivo rappresentabile")

let format_index = function
  | `String "small" -> 0
  | `String "medium" -> 1
  | `String "large" -> 2
  | _ -> invalid "format deve essere small, medium o large"

let parse_quote body =
  let fields = object_fields (Yojson.Safe.from_string body) in
  let duration =
    positive_integer "duration_minutes" (required "duration_minutes" fields)
  in
  let bags =
    match required "bags" fields with
    | `List (_ :: _ as bags) -> bags
    | _ -> invalid "bags deve essere un array non vuoto"
  in
  let quantities = Array.make 3 0 in
  List.iter
    (fun bag ->
      let fields = object_fields bag in
      let index = format_index (required "format" fields) in
      let quantity = positive_integer "quantity" (required "quantity" fields) in
      quantities.(index) <- add quantities.(index) quantity)
    bags;
  (duration, quantities)

(* Calcola min(hours * hourly_cents, daily_cap_cents) senza
   moltiplicare prima del confronto, evitando overflow intermedi. *)
let capped_hours tariff hours =
  if hours = 0 then 0
  else if tariff.hourly_cents > tariff.daily_cap_cents / hours then
    tariff.daily_cap_cents
  else hours * tariff.hourly_cents

let unit_price tariff duration =
  let days = duration / 1440 in
  let remainder = duration mod 1440 in
  let hours = remainder / 60 + (if remainder mod 60 = 0 then 0 else 1) in
  add
    (multiply days (capped_hours tariff 24))
    (capped_hours tariff hours)

let quote_json config duration quantities =
  let formats =
    [| ("small", config.small); ("medium", config.medium); ("large", config.large) |]
  in
  let total_bags = Array.fold_left add 0 quantities in
  let subtotal = ref 0 in
  let lines = ref [] in
  Array.iteri
    (fun index (name, tariff) ->
      let quantity = quantities.(index) in
      if quantity > 0 then begin
        let unit_cents = unit_price tariff duration in
        let line_cents = multiply unit_cents quantity in
        subtotal := add !subtotal line_cents;
        lines :=
          `Assoc [
            ("format", `String name);
            ("quantity", `Int quantity);
            ("unit_cents", `Int unit_cents);
            ("line_cents", `Int line_cents)
          ] :: !lines
      end)
    formats;
  let discount =
    if total_bags >= config.discount_threshold then
      (* Identico a floor(subtotal * percent / 100), senza overflow
         nel prodotto iniziale. *)
      (!subtotal / 100) * config.discount_percent
      + ((!subtotal mod 100) * config.discount_percent / 100)
    else 0
  in
  `Assoc [
    ("duration_minutes", `Int duration);
    ("total_bags", `Int total_bags);
    ("lines", `List (List.rev !lines));
    ("subtotal_cents", `Int !subtotal);
    ("discount_cents", `Int discount);
    ("total_cents", `Int (!subtotal - discount))
  ]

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

let respond ?(status = `OK) json =
  Dream.json ~status (Yojson.Safe.to_string json)

let error message =
  respond ~status:`Bad_Request (`Assoc [("error", `String message)])

let routes config =
  [
    Dream.post "/quotes" (fun request ->
      Lwt.bind (Dream.body request) (fun body ->
        try
          let duration, quantities = parse_quote body in
          respond (quote_json config duration quantities)
        with
        | Invalid_quote message -> error message
        | Yojson.Json_error _ -> error "JSON non valido"));
    Dream.get "/tariffs" (fun _ -> respond (config_json config))
  ]

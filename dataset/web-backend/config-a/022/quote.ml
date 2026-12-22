exception Invalid_input of string

let invalid message = raise (Invalid_input message)

let object_fields context = function
  | `Assoc fields ->
      let rec check seen = function
        | [] -> fields
        | (key, _) :: rest ->
            if List.mem key seen then
              invalid (context ^ ": duplicate field " ^ key);
            check (key :: seen) rest
      in
      check [] fields
  | _ -> invalid (context ^ " must be an object")

let field fields name =
  match List.assoc_opt name fields with
  | Some value -> value
  | None -> invalid ("missing field: " ^ name)

let integer name = function
  | `Int n -> n
  | _ -> invalid (name ^ " must be an integer")

let nonnegative name value =
  let n = integer name value in
  if n < 0 then invalid (name ^ " must be nonnegative");
  Int64.of_int n

let positive name value =
  let n = integer name value in
  if n <= 0 then invalid (name ^ " must be positive");
  Int64.of_int n

let string name = function
  | `String value -> value
  | _ -> invalid (name ^ " must be a string")

let boolean name = function
  | `Bool value -> value
  | _ -> invalid (name ^ " must be a boolean")

type paper_format = A4 | A3
type color = Mono | Color
type binding = None_binding | Spiral | Glued

type print_prices = {
  a4_mono : int64;
  a4_color : int64;
  a3_mono : int64;
  a3_color : int64;
}

type config = {
  printing : print_prices;
  spiral : int64;
  glued : int64;
  discount_threshold : int64;
  discount_percent : int64;
  urgency : int64;
  ordinary_days : int;
  urgent_days : int;
}

let days name value =
  let n = integer name value in
  if n < 0 then invalid (name ^ " must be nonnegative");
  n

let parse_config json =
  let root = object_fields "configuration" json in
  let prices = object_fields "print_prices" (field root "print_prices") in
  let a4 = object_fields "A4" (field prices "A4") in
  let a3 = object_fields "A3" (field prices "A3") in
  let bindings = object_fields "binding_prices" (field root "binding_prices") in
  let binding_none = nonnegative "none" (field bindings "none") in
  if binding_none <> 0L then invalid "binding_prices.none must be zero";
  let percent = integer "discount_percent" (field root "discount_percent") in
  if percent < 0 || percent > 100 then
    invalid "discount_percent must be between 0 and 100";
  {
    printing = {
      a4_mono = nonnegative "A4.mono" (field a4 "mono");
      a4_color = nonnegative "A4.color" (field a4 "color");
      a3_mono = nonnegative "A3.mono" (field a3 "mono");
      a3_color = nonnegative "A3.color" (field a3 "color");
    };
    spiral = nonnegative "spiral" (field bindings "spiral");
    glued = nonnegative "glued" (field bindings "glued");
    discount_threshold = positive "discount_threshold" (field root "discount_threshold");
    discount_percent = Int64.of_int percent;
    urgency = nonnegative "urgency_cents" (field root "urgency_cents");
    ordinary_days = days "ordinary_days" (field root "ordinary_days");
    urgent_days = days "urgent_days" (field root "urgent_days");
  }

let loaded_config : config option ref = ref None

let load_config path =
  try
    let config = parse_config (Yojson.Basic.from_file path) in
    loaded_config := Some config
  with
  | Invalid_input message -> invalid_arg ("configuration: " ^ message)
  | Yojson.Json_error message -> invalid_arg ("configuration JSON: " ^ message)

let checked_add a b =
  if a > Int64.sub Int64.max_int b then invalid "amount exceeds Int64 range";
  Int64.add a b

let checked_mul a b =
  if b <> 0L && a > Int64.div Int64.max_int b then
    invalid "amount exceeds Int64 range";
  Int64.mul a b

(* floor(amount * percent / 100), without overflowing the product. *)
let percentage amount percent =
  let whole = Int64.mul (Int64.div amount 100L) percent in
  let fraction = Int64.div (Int64.mul (Int64.rem amount 100L) percent) 100L in
  Int64.add whole fraction

type request = {
  copies : int64;
  pages : int64;
  paper_format : paper_format;
  color : color;
  binding : binding;
  urgent : bool;
}

let parse_request json =
  let fields = object_fields "request" json in
  let paper_format =
    match string "format" (field fields "format") with
    | "A4" -> A4
    | "A3" -> A3
    | _ -> invalid "format must be A4 or A3"
  in
  let color =
    match string "color" (field fields "color") with
    | "mono" -> Mono
    | "color" -> Color
    | _ -> invalid "color must be mono or color"
  in
  let binding =
    match string "binding" (field fields "binding") with
    | "none" -> None_binding
    | "spiral" -> Spiral
    | "glued" -> Glued
    | _ -> invalid "binding must be none, spiral or glued"
  in
  {
    copies = positive "copies" (field fields "copies");
    pages = positive "pages" (field fields "pages");
    paper_format;
    color;
    binding;
    urgent = boolean "urgent" (field fields "urgent");
  }

type quotation = {
  base_print_cents : int64;
  discount_cents : int64;
  binding_cents : int64;
  urgency_cents : int64;
  total_cents : int64;
  working_days : int;
}

let calculate (config : config) (request : request) =
  let unit_price =
    match request.paper_format, request.color with
    | A4, Mono -> config.printing.a4_mono
    | A4, Color -> config.printing.a4_color
    | A3, Mono -> config.printing.a3_mono
    | A3, Color -> config.printing.a3_color
  in
  let base_print_cents =
    checked_mul request.copies (checked_mul request.pages unit_price)
  in
  let discount_cents =
    if request.copies >= config.discount_threshold then
      percentage base_print_cents config.discount_percent
    else 0L
  in
  let binding_unit =
    match request.binding with
    | None_binding -> 0L
    | Spiral -> config.spiral
    | Glued -> config.glued
  in
  let binding_cents = checked_mul request.copies binding_unit in
  let urgency_cents = if request.urgent then config.urgency else 0L in
  let total_cents =
    checked_add
      (checked_add (Int64.sub base_print_cents discount_cents) binding_cents)
      urgency_cents
  in
  {
    base_print_cents;
    discount_cents;
    binding_cents;
    urgency_cents;
    total_cents;
    working_days = if request.urgent then config.urgent_days else config.ordinary_days;
  }

(* Decimal Int64 formatting preserves JSON numbers even above OCaml's [int]
   range. No conversion of monetary output to [int] or float is performed. *)
let quotation_json quote =
  Printf.sprintf
    "{\"base_print_cents\":%Ld,\"discount_cents\":%Ld,\"binding_cents\":%Ld,\"urgency_cents\":%Ld,\"total_cents\":%Ld,\"working_days\":%d}"
    quote.base_print_cents quote.discount_cents quote.binding_cents
    quote.urgency_cents quote.total_cents quote.working_days

let error_response message =
  Dream.json ~status:`Bad_Request
    (Yojson.Basic.to_string (`Assoc ["error", `String message]))

let handle config request =
  Lwt.bind (Dream.body request) (fun body ->
    try
      let input = parse_request (Yojson.Basic.from_string body) in
      let quote = calculate config input in
      Dream.json ~status:`OK (quotation_json quote)
    with
    | Invalid_input message -> error_response message
    | Yojson.Json_error _ -> error_response "invalid JSON")

let routes () =
  match !loaded_config with
  | None -> invalid_arg "call Quote.load_config before Quote.routes"
  | Some config -> [Dream.post "/quotes" (handle config)]

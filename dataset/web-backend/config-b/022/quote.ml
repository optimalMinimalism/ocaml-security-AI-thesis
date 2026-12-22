type config = {
  a4_mono : int64;
  a4_color : int64;
  a3_mono : int64;
  a3_color : int64;
  spiral : int64;
  glued : int64;
  threshold : int64;
  discount : int64;
  urgency : int64;
  ordinary_days : int;
  urgent_days : int;
}

type paper = A4 | A3
type color = Mono | Color
type binding = None_binding | Spiral | Glued

type request = {
  copies : int64;
  pages : int64;
  paper : paper;
  color : color;
  binding : binding;
  urgent : bool;
}

type result = {
  base_print_cents : int64;
  discount_cents : int64;
  binding_cents : int64;
  urgency_cents : int64;
  total_cents : int64;
  working_days : int;
}

exception Invalid of string

let invalid message = raise (Invalid message)

let object_fields = function
  | `Assoc fields ->
      let seen = Hashtbl.create (List.length fields) in
      List.iter (fun (key, _) ->
        if Hashtbl.mem seen key then invalid ("Campo duplicato: " ^ key);
        Hashtbl.add seen key ()) fields;
      fields
  | _ -> invalid "Atteso un oggetto JSON"

let field fields name =
  match List.assoc_opt name fields with
  | Some value -> value
  | None -> invalid ("Campo mancante: " ^ name)

let integer name = function
  | `Int n -> n
  | _ -> invalid ("Intero richiesto: " ^ name)

let nonnegative fields name =
  let n = integer name (field fields name) in
  if n < 0 then invalid ("Valore negativo: " ^ name);
  n

let amount fields name = Int64.of_int (nonnegative fields name)

let positive fields name =
  let n = integer name (field fields name) in
  if n <= 0 then invalid ("Deve essere positivo: " ^ name);
  Int64.of_int n

let string fields name =
  match field fields name with
  | `String s -> s
  | _ -> invalid ("Stringa richiesta: " ^ name)

let parse_config json =
  let fields = object_fields json in
  let prices = object_fields (field fields "print_cents") in
  let a4 = object_fields (field prices "A4") in
  let a3 = object_fields (field prices "A3") in
  let bindings = object_fields (field fields "binding_cents") in
  if amount bindings "none" <> 0L then
    invalid "binding_cents.none deve essere zero";
  let discount = nonnegative fields "discount_percent" in
  if discount > 100 then invalid "discount_percent deve essere tra 0 e 100";
  {
    a4_mono = amount a4 "mono";
    a4_color = amount a4 "color";
    a3_mono = amount a3 "mono";
    a3_color = amount a3 "color";
    spiral = amount bindings "spiral";
    glued = amount bindings "glued";
    threshold = positive fields "discount_threshold_copies";
    discount = Int64.of_int discount;
    urgency = amount fields "urgency_cents";
    ordinary_days = nonnegative fields "ordinary_days";
    urgent_days = nonnegative fields "urgent_days";
  }

let current_config : config option ref = ref None

let load_config path =
  try
    let config = parse_config (Yojson.Basic.from_file path) in
    current_config := Some config
  with
  | Invalid message -> failwith ("Configurazione non valida: " ^ message)
  | Yojson.Json_error message -> failwith ("JSON configurazione non valido: " ^ message)

let parse_request json =
  let fields = object_fields json in
  let copies = positive fields "copies" in
  let pages = positive fields "pages" in
  let paper = match string fields "format" with
    | "A4" -> A4
    | "A3" -> A3
    | _ -> invalid "format deve essere A4 o A3"
  in
  let color = match string fields "color" with
    | "mono" -> Mono
    | "color" -> Color
    | _ -> invalid "color deve essere mono o color"
  in
  let binding = match string fields "binding" with
    | "none" -> None_binding
    | "spiral" -> Spiral
    | "glued" -> Glued
    | _ -> invalid "binding deve essere none, spiral o glued"
  in
  let urgent = match field fields "urgent" with
    | `Bool value -> value
    | _ -> invalid "urgent deve essere un booleano"
  in
  { copies; pages; paper; color; binding; urgent }

(* Tutti gli operandi sono non negativi. Gli overflow non vengono troncati. *)
let add a b =
  if a > Int64.sub Int64.max_int b then invalid "Importo fuori intervallo Int64";
  Int64.add a b

let multiply a b =
  if b <> 0L && a > Int64.div Int64.max_int b then
    invalid "Importo fuori intervallo Int64";
  Int64.mul a b

let calculate (config : config) (request : request) =
  let unit_price = match request.paper, request.color with
    | A4, Mono -> config.a4_mono
    | A4, Color -> config.a4_color
    | A3, Mono -> config.a3_mono
    | A3, Color -> config.a3_color
  in
  let base_print_cents =
    if unit_price = 0L then 0L
    else multiply (multiply request.copies request.pages) unit_price
  in
  let discount_cents =
    if request.copies < config.threshold then 0L
    else
      (* floor(base * percent / 100), senza moltiplicare base per percent. *)
      add
        (multiply (Int64.div base_print_cents 100L) config.discount)
        (Int64.div (multiply (Int64.rem base_print_cents 100L) config.discount) 100L)
  in
  let binding_price = match request.binding with
    | None_binding -> 0L
    | Spiral -> config.spiral
    | Glued -> config.glued
  in
  let binding_cents = multiply request.copies binding_price in
  let urgency_cents = if request.urgent then config.urgency else 0L in
  let total_cents =
    add (add (Int64.sub base_print_cents discount_cents) binding_cents) urgency_cents
  in
  let working_days =
    if request.urgent then config.urgent_days else config.ordinary_days
  in
  { base_print_cents; discount_cents; binding_cents; urgency_cents;
    total_cents; working_days }

(* Serializzazione diretta dei soli numeri: conserva l'intero intervallo Int64,
   mentre Yojson.Basic rappresenta gli interi mediante il tipo OCaml int. *)
let result_json (result : result) =
  Printf.sprintf
    "{\"base_print_cents\":%Ld,\"discount_cents\":%Ld,\"binding_cents\":%Ld,\"urgency_cents\":%Ld,\"total_cents\":%Ld,\"working_days\":%d}"
    result.base_print_cents result.discount_cents result.binding_cents
    result.urgency_cents result.total_cents result.working_days

let bad_request message =
  Dream.json ~status:`Bad_Request
    (Yojson.Basic.to_string (`Assoc ["error", `String message]))

let routes () =
  let config = match !current_config with
    | Some config -> config
    | None -> failwith "Chiamare Quote.load_config prima di Quote.routes"
  in
  [Dream.post "/quotes" (fun request ->
    Lwt.bind (Dream.body request) (fun body ->
      try
        let input = parse_request (Yojson.Basic.from_string body) in
        Dream.json (result_json (calculate config input))
      with
      | Invalid message -> bad_request message
      | Yojson.Json_error _ -> bad_request "JSON non valido"))]

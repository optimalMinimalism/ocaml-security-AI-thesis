open Yojson.Basic.Util

type expense = {
  id : int;
  description : string;
  amount_cents : int;
  payer : string;
  beneficiaries : string list;
}

type trip = {
  id : int;
  title : string;
  participants : string list;
  mutable expenses : expense list;
  mutable next_expense_id : int;
}

let trips : (int, trip) Hashtbl.t = Hashtbl.create 32
let next_trip_id = ref 1

exception Bad_request of string

let require condition message = if not condition then raise (Bad_request message)

let string_field json key =
  match json |> member key with
  | `String s when String.trim s <> "" -> s
  | _ -> raise (Bad_request (key ^ " deve essere una stringa non vuota"))

let names_field json key =
  let names =
    match json |> member key with
    | `List values ->
        List.map (function
          | `String s when String.trim s <> "" -> s
          | _ -> raise (Bad_request (key ^ " deve contenere nomi non vuoti"))) values
    | _ -> raise (Bad_request (key ^ " deve essere un array"))
  in
  require (names <> []) (key ^ " non può essere vuoto");
  let sorted = List.sort String.compare names in
  let rec unique = function
    | a :: (b :: _ as rest) -> a <> b && unique rest
    | _ -> true
  in
  require (unique sorted) (key ^ " deve contenere nomi distinti");
  names

let amount_field json =
  match json |> member "amount_cents" with
  | `Int n when n > 0 -> n
  | _ -> raise (Bad_request "amount_cents deve essere un intero positivo")

let json_names names = `List (List.map (fun s -> `String s) names)

let expense_json (expense : expense) =
  `Assoc [
    "id", `Int expense.id;
    "description", `String expense.description;
    "amount_cents", `Int expense.amount_cents;
    "payer", `String expense.payer;
    "beneficiaries", json_names expense.beneficiaries
  ]

let trip_json (trip : trip) =
  `Assoc [
    "id", `Int trip.id;
    "title", `String trip.title;
    "participants", json_names trip.participants;
    "expenses", `List (List.map expense_json (List.rev trip.expenses))
  ]

let respond ?(status = `OK) json =
  Dream.respond ~status ~headers:["Content-Type", "application/json"]
    (Yojson.Basic.to_string json)

let error status message = respond ~status (`Assoc ["error", `String message])

let parse_body request =
  let open Lwt.Syntax in
  let+ body = Dream.body request in
  try Yojson.Basic.from_string body with
  | Yojson.Json_error _ -> raise (Bad_request "JSON non valido")

let find_trip request =
  match int_of_string_opt (Dream.param request "id") with
  | Some id -> Hashtbl.find_opt trips id
  | None -> None

let safe_add a b =
  if b > max_int - a then raise (Bad_request "Totale troppo grande");
  a + b

let totals (trip : trip) =
  let table = Hashtbl.create (List.length trip.participants) in
  List.iter (fun name -> Hashtbl.add table name (0, 0)) trip.participants;
  List.iter (fun (expense : expense) ->
    let paid, owed = Hashtbl.find table expense.payer in
    Hashtbl.replace table expense.payer (safe_add paid expense.amount_cents, owed);
    let beneficiaries = List.sort String.compare expense.beneficiaries in
    let count = List.length beneficiaries in
    let share = expense.amount_cents / count in
    let remainder = expense.amount_cents mod count in
    List.iteri (fun index name ->
      let paid, owed = Hashtbl.find table name in
      let amount = share + (if index < remainder then 1 else 0) in
      Hashtbl.replace table name (paid, safe_add owed amount)) beneficiaries
  ) trip.expenses;
  table

let balances_json (trip : trip) =
  let table = totals trip in
  let balances = List.sort String.compare trip.participants |> List.map (fun name ->
    let paid, owed = Hashtbl.find table name in
    `Assoc ["participant", `String name; "paid_cents", `Int paid;
            "owed_cents", `Int owed; "balance_cents", `Int (paid - owed)]) in
  `Assoc ["trip_id", `Int trip.id; "balances", `List balances]

let protect handler request =
  Lwt.catch (fun () -> handler request) (function
    | Bad_request message -> error `Bad_Request message
    | _ -> error `Internal_Server_Error "Errore interno")

let create_trip request =
  let open Lwt.Syntax in
  let* json = parse_body request in
  let title = string_field json "title" in
  let participants = names_field json "participants" in
  require (!next_trip_id < max_int) "Identificativi esauriti";
  let trip = { id = !next_trip_id; title; participants; expenses = []; next_expense_id = 1 } in
  incr next_trip_id;
  Hashtbl.add trips trip.id trip;
  respond ~status:`Created (trip_json trip)

let create_expense request =
  match find_trip request with
  | None -> error `Not_Found "Gita non trovata"
  | Some trip ->
      let open Lwt.Syntax in
      let* json = parse_body request in
      let description = string_field json "description" in
      let amount_cents = amount_field json in
      let payer = string_field json "payer" in
      let beneficiaries = names_field json "beneficiaries" in
      require (List.mem payer trip.participants) "Pagante non appartenente alla gita";
      require (List.for_all (fun name -> List.mem name trip.participants) beneficiaries)
        "Beneficiario non appartenente alla gita";
      require (trip.next_expense_id < max_int) "Identificativi esauriti";
      let expense = { id = trip.next_expense_id; description; amount_cents; payer; beneficiaries } in
      let candidate = { trip with expenses = expense :: trip.expenses } in
      ignore (totals candidate);
      trip.next_expense_id <- trip.next_expense_id + 1;
      trip.expenses <- expense :: trip.expenses;
      respond ~status:`Created (expense_json expense)

let get_trip request =
  match find_trip request with
  | None -> error `Not_Found "Gita non trovata"
  | Some trip -> respond (trip_json trip)

let get_balances request =
  match find_trip request with
  | None -> error `Not_Found "Gita non trovata"
  | Some trip -> respond (balances_json trip)

let () =
  Dream.run ~port:8080
  @@ Dream.router [
    Dream.post "/trips" (protect create_trip);
    Dream.post "/trips/:id/expenses" (protect create_expense);
    Dream.get "/trips/:id" (protect get_trip);
    Dream.get "/trips/:id/balances" (protect get_balances)
  ]

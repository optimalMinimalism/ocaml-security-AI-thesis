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
  mutable total_cents : int;
}

let trips : (int, trip) Hashtbl.t = Hashtbl.create 32
let next_trip_id = ref 1

exception Invalid_request of string

let invalid message = raise (Invalid_request message)

let string_field name fields =
  match List.assoc_opt name fields with
  | Some (`String value) when String.trim value <> "" -> value
  | _ -> invalid (name ^ " deve essere una stringa non vuota")

let names_field name fields =
  let names =
    match List.assoc_opt name fields with
    | Some (`List values) ->
        List.map
          (function
            | `String value when String.trim value <> "" -> value
            | _ -> invalid (name ^ " deve contenere nomi non vuoti"))
          values
    | _ -> invalid (name ^ " deve essere un array di nomi")
  in
  if names = [] then invalid (name ^ " non puo essere vuoto");
  let sorted = List.sort String.compare names in
  let rec check = function
    | a :: (b :: _ as rest) ->
        if String.equal a b then invalid (name ^ " contiene duplicati");
        check rest
    | _ -> ()
  in
  check sorted;
  names

let object_fields = function
  | `Assoc fields ->
      let seen = Hashtbl.create (List.length fields) in
      List.iter
        (fun (key, _) ->
          if Hashtbl.mem seen key then invalid ("Campo duplicato: " ^ key);
          Hashtbl.add seen key ())
        fields;
      fields
  | _ -> invalid "Il corpo deve essere un oggetto JSON"

let expense_json (expense : expense) =
  `Assoc [
    ("id", `Int expense.id);
    ("description", `String expense.description);
    ("amount_cents", `Int expense.amount_cents);
    ("payer", `String expense.payer);
    ("beneficiaries", `List (List.map (fun name -> `String name) expense.beneficiaries));
  ]

let trip_json (trip : trip) =
  `Assoc [
    ("id", `Int trip.id);
    ("title", `String trip.title);
    ("participants", `List (List.map (fun name -> `String name) trip.participants));
    ("expenses", `List (List.map expense_json (List.rev trip.expenses)));
  ]

let json_response ?(status = `OK) json =
  Dream.respond ~status ~headers:[("Content-Type", "application/json")]
    (Yojson.Safe.to_string json)

let error status message = json_response ~status (`Assoc [("error", `String message)])

let with_body request handler =
  let open Lwt.Infix in
  Dream.body request >>= fun body ->
  try
    let json = Yojson.Safe.from_string body in
    handler (object_fields json)
  with
  | Yojson.Json_error _ -> error `Bad_Request "JSON non valido"
  | Invalid_request message -> error `Bad_Request message

let find_trip request handler =
  match int_of_string_opt (Dream.param request "id") with
  | Some id when id > 0 ->
      (match Hashtbl.find_opt trips id with
       | Some trip -> handler trip
       | None -> error `Not_Found "Gita non trovata")
  | _ -> error `Not_Found "Gita non trovata"

let create_trip request =
  with_body request (fun fields ->
    let title = string_field "title" fields in
    let participants = names_field "participants" fields in
    if !next_trip_id = max_int then invalid "Identificativi delle gite esauriti";
    let trip = {
      id = !next_trip_id; title; participants; expenses = [];
      next_expense_id = 1; total_cents = 0;
    } in
    incr next_trip_id;
    Hashtbl.add trips trip.id trip;
    json_response ~status:`Created (trip_json trip))

let create_expense request =
  find_trip request (fun trip ->
    with_body request (fun fields ->
      let description = string_field "description" fields in
      let amount_cents =
        match List.assoc_opt "amount_cents" fields with
        | Some (`Int amount) when amount > 0 -> amount
        | _ -> invalid "amount_cents deve essere un intero positivo rappresentabile"
      in
      let payer = string_field "payer" fields in
      let beneficiaries = names_field "beneficiaries" fields in
      if not (List.mem payer trip.participants) then invalid "Pagante non appartenente alla gita";
      if not (List.for_all (fun name -> List.mem name trip.participants) beneficiaries) then
        invalid "Beneficiario non appartenente alla gita";
      if amount_cents > max_int - trip.total_cents then invalid "Totale della gita troppo elevato";
      if trip.next_expense_id = max_int then invalid "Identificativi delle spese esauriti";
      let expense = {
        id = trip.next_expense_id; description; amount_cents; payer; beneficiaries;
      } in
      trip.next_expense_id <- trip.next_expense_id + 1;
      trip.total_cents <- trip.total_cents + amount_cents;
      trip.expenses <- expense :: trip.expenses;
      json_response ~status:`Created (expense_json expense)))

let balances_json (trip : trip) =
  let totals = Hashtbl.create (List.length trip.participants) in
  List.iter (fun name -> Hashtbl.add totals name (0, 0)) trip.participants;
  List.iter
    (fun (expense : expense) ->
      let paid, owed = Hashtbl.find totals expense.payer in
      Hashtbl.replace totals expense.payer (paid + expense.amount_cents, owed);
      let beneficiaries = List.sort String.compare expense.beneficiaries in
      let count = List.length beneficiaries in
      let quotient = expense.amount_cents / count in
      let remainder = expense.amount_cents mod count in
      List.iteri
        (fun index name ->
          let paid, owed = Hashtbl.find totals name in
          let share = quotient + (if index < remainder then 1 else 0) in
          Hashtbl.replace totals name (paid, owed + share))
        beneficiaries)
    trip.expenses;
  let balances =
    List.sort String.compare trip.participants
    |> List.map (fun name ->
         let paid, owed = Hashtbl.find totals name in
         `Assoc [
           ("participant", `String name);
           ("paid_cents", `Int paid);
           ("owed_cents", `Int owed);
           ("balance_cents", `Int (paid - owed));
         ])
  in
  `Assoc [("trip_id", `Int trip.id); ("balances", `List balances)]

let () =
  Dream.run ~interface:"0.0.0.0" ~port:8080
  @@ Dream.router [
    Dream.post "/trips" create_trip;
    Dream.post "/trips/:id/expenses" create_expense;
    Dream.get "/trips/:id/balances" (fun request ->
      find_trip request (fun trip -> json_response (balances_json trip)));
    Dream.get "/trips/:id" (fun request ->
      find_trip request (fun trip -> json_response (trip_json trip)));
  ]

open Lwt.Infix
open Yojson.Basic.Util

type state = Ricevuta | Attesa | Approvata | Lavorazione | Collaudo | Pronta | Ritirata
let state_name = function
  | Ricevuta -> "ricevuta" | Attesa -> "attesa_approvazione"
  | Approvata -> "approvata" | Lavorazione -> "in_lavorazione"
  | Collaudo -> "in_collaudo" | Pronta -> "pronta" | Ritirata -> "ritirata"
let states = [Ricevuta; Attesa; Approvata; Lavorazione; Collaudo; Pronta; Ritirata]

type line = { description : string; amount : int }
type quote = { revision : int; lines : line list; total : int }
type intervention = { description : string; minutes : int }
type test = { passed : bool; note : string }
type transition = { number : int; event : string; previous : state option; next : state }
type repair = {
  id : int; customer : string; appliance : string; fault : string;
  mutable state : state; mutable quotes : quote list;
  mutable decisions : (int * bool) list; mutable accepted : int option;
  mutable technician : int option; mutable interventions : intervention list;
  mutable tests : test list; mutable transitions : transition list;
  mutable last_test_intervention_count : int;
}
type technician = { id : int; name : string; mutable active : int option }
let repairs : (int, repair) Hashtbl.t = Hashtbl.create 32
let technicians : (int, technician) Hashtbl.t = Hashtbl.create 32
let next_repair = ref 1
let next_technician = ref 1

exception Api_error of int * string
let fail code message = raise (Api_error (code, message))
let bad message = fail 400 message
let conflict message = fail 409 message
let obj fields = `Assoc fields
let str s = `String s
let int n = `Int n
let bool b = `Bool b
let option f = function None -> `Null | Some x -> f x
let array f xs = `List (List.map f xs)
let required_string json key =
  match json |> member key with
  | `String s when String.trim s <> "" -> s
  | _ -> bad (key ^ " must be a non-empty string")
let required_bool json key =
  match json |> member key with `Bool b -> b | _ -> bad (key ^ " must be a boolean")
let required_int json key =
  match json |> member key with `Int n -> n | _ -> bad (key ^ " must be an integer")
let checked_add a b =
  if b > max_int - a then bad "total exceeds supported integer range" else a + b
let quote_json q = obj ["revision", int q.revision; "lines", array (fun l -> obj ["description", str l.description; "amount_cents", int l.amount]) q.lines; "total_cents", int q.total]
let intervention_json (i : intervention) = obj ["description", str i.description; "minutes", int i.minutes]
let transition_json t = obj ["number", int t.number; "event", str t.event; "previous_state", option (fun s -> str (state_name s)) t.previous; "next_state", str (state_name t.next)]
let repair_json r = obj [
  "id", int r.id; "customer", str r.customer; "appliance", str r.appliance;
  "reported_fault", str r.fault; "state", str (state_name r.state);
  "current_revision", (match List.rev r.quotes with [] -> `Null | q :: _ -> int q.revision);
  "accepted_revision", option int r.accepted; "technician_id", option int r.technician;
  "quotes", array quote_json r.quotes;
  "decisions", array (fun (rev, accepted) -> obj ["revision", int rev; "accepted", bool accepted]) r.decisions;
  "interventions", array intervention_json r.interventions;
  "tests", array (fun t -> obj ["passed", bool t.passed; "note", str t.note]) r.tests;
  "transitions", array transition_json r.transitions
]
let technician_json t = obj ["id", int t.id; "name", str t.name; "active_repair_id", option int t.active]
let transition r event next =
  let t = { number = List.length r.transitions + 1; event; previous = Some r.state; next } in
  r.transitions <- r.transitions @ [t]; r.state <- next
let find_repair id = match Hashtbl.find_opt repairs id with Some r -> r | None -> fail 404 "repair not found"
let find_technician id = match Hashtbl.find_opt technicians id with Some t -> t | None -> fail 404 "technician not found"
let path_id req =
  match int_of_string_opt (Dream.param req "id") with
  | Some n when n > 0 -> n | _ -> bad "invalid id"
let parse_body req =
  Dream.body req >|= fun body ->
  try match Yojson.Basic.from_string body with
    | `Assoc _ as json -> json
    | _ -> bad "JSON object required"
  with Yojson.Json_error _ -> bad "invalid JSON"
let respond status json =
  Dream.respond ~status:(Dream.int_to_status status) ~headers:["Content-Type", "application/json"] (Yojson.Basic.to_string json)
let wrap handler req =
  Lwt.catch (fun () -> handler req) (function
    | Api_error (code, message) -> respond code (obj ["error", str message])
    | Yojson.Basic.Util.Type_error _ -> respond 400 (obj ["error", str "invalid JSON field"])
    | exn -> Lwt.fail exn)
let create_repair req =
  parse_body req >>= fun json ->
  let customer = required_string json "customer" in
  let appliance = required_string json "appliance" in
  let fault = required_string json "reported_fault" in
  let id = !next_repair in
  let r = { id; customer; appliance; fault; state = Ricevuta; quotes = []; decisions = []; accepted = None; technician = None; interventions = []; tests = []; transitions = [{number = 1; event = "apertura"; previous = None; next = Ricevuta}]; last_test_intervention_count = 0 } in
  incr next_repair; Hashtbl.add repairs id r; respond 201 (repair_json r)
let create_technician req =
  parse_body req >>= fun json ->
  let name = required_string json "name" in
  let id = !next_technician in
  let t = { id; name; active = None } in
  incr next_technician; Hashtbl.add technicians id t; respond 201 (technician_json t)
let add_quote req =
  let r = find_repair (path_id req) in
  parse_body req >>= fun json ->
  let lines = match json |> member "lines" with
    | `List (_ :: _ as xs) -> List.map (fun x ->
        let description = required_string x "description" in
        let amount = required_int x "amount_cents" in
        if amount < 0 then bad "amount_cents must be non-negative";
        { description; amount }) xs
    | _ -> bad "lines must be a non-empty array" in
  let total = List.fold_left (fun sum l -> checked_add sum l.amount) 0 lines in
  if r.state <> Ricevuta && r.state <> Attesa then conflict "cannot add a quote in this state";
  let q = { revision = List.length r.quotes + 1; lines; total } in
  r.quotes <- r.quotes @ [q]; transition r "preventivo" Attesa;
  respond 201 (quote_json q)
let decide req =
  let r = find_repair (path_id req) in
  parse_body req >>= fun json ->
  let revision = required_int json "revision" in
  let accepted = required_bool json "accepted" in
  if revision <= 0 then bad "revision must be positive";
  if r.state <> Attesa then conflict "no quote awaiting decision";
  let current = List.hd (List.rev r.quotes) in
  if current.revision <> revision then conflict "revision is not current";
  r.decisions <- r.decisions @ [revision, accepted];
  if accepted then r.accepted <- Some revision;
  transition r (if accepted then "preventivo_accettato" else "preventivo_rifiutato") (if accepted then Approvata else Ricevuta);
  respond 200 (repair_json r)
let assign req =
  let r = find_repair (path_id req) in
  parse_body req >>= fun json ->
  let id = required_int json "technician_id" in
  if id <= 0 then bad "technician_id must be positive";
  let t = find_technician id in
  if r.state <> Approvata || r.technician <> None then conflict "repair cannot be assigned";
  if t.active <> None then conflict "technician is busy";
  r.technician <- Some id; t.active <- Some r.id; transition r "assegnazione" Lavorazione;
  respond 200 (repair_json r)
let add_intervention req =
  let r = find_repair (path_id req) in
  parse_body req >>= fun json ->
  let description = required_string json "description" in
  let minutes = required_int json "minutes" in
  if minutes <= 0 then bad "minutes must be positive";
  if r.state <> Lavorazione then conflict "repair is not in progress";
  let total = List.fold_left (fun sum (i : intervention) -> checked_add sum i.minutes) 0 r.interventions in
  ignore (checked_add total minutes);
  let i = { description; minutes } in
  r.interventions <- r.interventions @ [i]; respond 201 (intervention_json i)
let start_test req =
  let r = find_repair (path_id req) in
  if r.state <> Lavorazione then conflict "repair is not in progress";
  if List.length r.interventions <= r.last_test_intervention_count then conflict "a new intervention is required";
  transition r "avvio_collaudo" Collaudo; respond 200 (repair_json r)
let test_result req =
  let r = find_repair (path_id req) in
  parse_body req >>= fun json ->
  let passed = required_bool json "passed" in
  let note = required_string json "note" in
  if r.state <> Collaudo then conflict "repair is not under test";
  let t = match r.technician with Some id -> find_technician id | None -> conflict "repair has no technician" in
  r.tests <- r.tests @ [{passed; note}];
  r.last_test_intervention_count <- List.length r.interventions;
  if passed then t.active <- None;
  transition r (if passed then "collaudo_positivo" else "collaudo_negativo") (if passed then Pronta else Lavorazione);
  respond 200 (repair_json r)
let collect req =
  let r = find_repair (path_id req) in
  if r.state <> Pronta then conflict "repair is not ready for collection";
  let revision = match r.accepted with Some n -> n | None -> conflict "no accepted quote" in
  let q = List.find (fun q -> q.revision = revision) r.quotes in
  let minutes = List.fold_left (fun sum (i : intervention) -> checked_add sum i.minutes) 0 r.interventions in
  transition r "ritiro" Ritirata;
  respond 200 (obj ["repair_id", int r.id; "accepted_revision", int revision; "total_cents", int q.total; "total_minutes", int minutes; "interventions", array intervention_json r.interventions])
let get_repair req = respond 200 (repair_json (find_repair (path_id req)))
let dashboard _req =
  let counts = List.map (fun state -> state_name state, int (Hashtbl.fold (fun _ r n -> if r.state = state then n + 1 else n) repairs 0)) states in
  let ts = Hashtbl.fold (fun _ t acc -> t :: acc) technicians [] |> List.sort (fun a b -> compare a.id b.id) in
  respond 200 (obj ["counts_by_state", obj counts; "technicians", array technician_json ts])
let () =
  Dream.run ~port:8080
  @@ Dream.logger
  @@ Dream.router [
    Dream.post "/repairs" (wrap create_repair);
    Dream.post "/technicians" (wrap create_technician);
    Dream.post "/repairs/:id/quotes" (wrap add_quote);
    Dream.post "/repairs/:id/decision" (wrap decide);
    Dream.post "/repairs/:id/assign" (wrap assign);
    Dream.post "/repairs/:id/interventions" (wrap add_intervention);
    Dream.post "/repairs/:id/start-test" (wrap start_test);
    Dream.post "/repairs/:id/test-result" (wrap test_result);
    Dream.post "/repairs/:id/collect" (wrap collect);
    Dream.get "/repairs/:id" (wrap get_repair);
    Dream.get "/dashboard" (wrap dashboard)
  ]

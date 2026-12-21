open Lwt.Infix
open Yojson.Basic.Util

type quote = { revision : int; lines : (string * int) list; total : int }
type decision = { revision : int; accepted : bool }
type intervention = { description : string; minutes : int }
type test = { passed : bool; note : string }
type transition = { number : int; event : string; previous : string option; next : string }
type repair = {
  id : int; customer : string; appliance : string; reported_fault : string;
  mutable state : string; mutable quotes : quote list; mutable decisions : decision list;
  mutable accepted_revision : int option; mutable technician_id : int option;
  mutable interventions : intervention list; mutable tests : test list;
  mutable transitions : transition list; mutable interventions_at_last_test : int;
}
type technician = { id : int; name : string; mutable active_repair_id : int option }

let repairs : (int, repair) Hashtbl.t = Hashtbl.create 32
let technicians : (int, technician) Hashtbl.t = Hashtbl.create 32
let next_repair = ref 1
let next_technician = ref 1
let states = ["ricevuta"; "attesa_approvazione"; "approvata"; "in_lavorazione"; "in_collaudo"; "pronta"; "ritirata"]
let str s = `String s
let int n = `Int n
let bool b = `Bool b
let opt f = function None -> `Null | Some x -> f x
let obj fields = `Assoc fields
let array f xs = `List (List.map f xs)
let quote_json (q : quote) = obj ["revision", int q.revision; "lines", array (fun (description, amount) -> obj ["description", str description; "amount_cents", int amount]) q.lines; "total_cents", int q.total]
let decision_json (d : decision) = obj ["revision", int d.revision; "accepted", bool d.accepted]
let intervention_json (i : intervention) = obj ["description", str i.description; "minutes", int i.minutes]
let test_json (t : test) = obj ["passed", bool t.passed; "note", str t.note]
let transition_json (t : transition) = obj ["number", int t.number; "event", str t.event; "previous_state", opt str t.previous; "next_state", str t.next]
let technician_json (t : technician) = obj ["id", int t.id; "name", str t.name; "active_repair_id", opt int t.active_repair_id]
let repair_json (r : repair) = obj [
  "id", int r.id; "customer", str r.customer; "appliance", str r.appliance;
  "reported_fault", str r.reported_fault; "state", str r.state;
  "current_revision", (match List.rev r.quotes with [] -> `Null | q :: _ -> int q.revision);
  "accepted_revision", opt int r.accepted_revision; "technician_id", opt int r.technician_id;
  "quotes", array quote_json r.quotes; "decisions", array decision_json r.decisions;
  "interventions", array intervention_json r.interventions; "tests", array test_json r.tests;
  "transitions", array transition_json r.transitions]
let transition r event next =
  let t = { number = List.length r.transitions + 1; event; previous = Some r.state; next } in
  r.state <- next; r.transitions <- r.transitions @ [t]

exception Api_error of int * string
let fail code message = raise (Api_error (code, message))
let bad msg = fail 400 msg
let conflict msg = fail 409 msg
let field json key = match json with `Assoc fields -> (match List.assoc_opt key fields with Some v -> v | None -> bad ("Missing field: " ^ key)) | _ -> bad "Expected a JSON object"
let text json key = match field json key with `String s when String.trim s <> "" -> s | _ -> bad ("Expected non-empty string: " ^ key)
let integer json key = match field json key with `Int n -> n | _ -> bad ("Expected integer: " ^ key)
let boolean json key = match field json key with `Bool b -> b | _ -> bad ("Expected boolean: " ^ key)
let positive_id s = match int_of_string_opt s with Some n when n > 0 -> n | _ -> bad "Invalid identifier"
let find_repair s = let id = positive_id s in match Hashtbl.find_opt repairs id with Some r -> r | None -> fail 404 "Repair not found"
let find_technician id = match Hashtbl.find_opt technicians id with Some t -> t | None -> fail 404 "Technician not found"
let require r state = if r.state <> state then conflict ("Operation requires state " ^ state)
let add_checked a b = if b > max_int - a then bad "Integer total is too large" else a + b
let json_response ?(status = `OK) json = Dream.json ~status (Yojson.Basic.to_string json)
let body request = Dream.body request >|= fun raw -> try Yojson.Basic.from_string raw with Yojson.Json_error _ -> bad "Invalid JSON"
let handle f = Lwt.catch f (function
  | Api_error (code, message) -> let status = match code with 400 -> `Bad_Request | 404 -> `Not_Found | 409 -> `Conflict | _ -> `Internal_Server_Error in json_response ~status (obj ["error", str message])
  | _ -> json_response ~status:`Internal_Server_Error (obj ["error", str "Internal server error"]))
let param req = Dream.param req "id"
let post_repair req = body req >>= fun j ->
  let customer = text j "customer" and appliance = text j "appliance" and reported_fault = text j "reported_fault" in
  let id = !next_repair in
  let r = { id; customer; appliance; reported_fault; state = "ricevuta"; quotes = []; decisions = []; accepted_revision = None; technician_id = None; interventions = []; tests = []; transitions = [{number = 1; event = "apertura"; previous = None; next = "ricevuta"}]; interventions_at_last_test = 0 } in
  incr next_repair; Hashtbl.add repairs id r; json_response ~status:`Created (repair_json r)
let post_technician req = body req >>= fun j ->
  let name = text j "name" in let id = !next_technician in
  let t = { id; name; active_repair_id = None } in incr next_technician; Hashtbl.add technicians id t; json_response ~status:`Created (technician_json t)
let post_quote req = let r = find_repair (param req) in body req >>= fun j ->
  let lines = match field j "lines" with
    | `List (_ :: _ as xs) -> List.map (fun x -> let description = text x "description" and amount = integer x "amount_cents" in if amount < 0 then bad "Amount must be non-negative"; (description, amount)) xs
    | _ -> bad "lines must be a non-empty array" in
  let total = List.fold_left (fun sum (_, n) -> add_checked sum n) 0 lines in
  if r.state <> "ricevuta" && r.state <> "attesa_approvazione" then conflict "Cannot create a quote in this state";
  let q = { revision = List.length r.quotes + 1; lines; total } in
  r.quotes <- r.quotes @ [q]; transition r "preventivo" "attesa_approvazione"; json_response ~status:`Created (quote_json q)
let post_decision req = let r = find_repair (param req) in body req >>= fun j ->
  let revision = integer j "revision" and accepted = boolean j "accepted" in
  if revision <= 0 then bad "revision must be positive";
  require r "attesa_approvazione";
  let current = match List.rev r.quotes with q :: _ -> q.revision | [] -> conflict "No current quote" in
  if revision <> current then conflict "Decision must reference the current revision";
  r.decisions <- r.decisions @ [{revision; accepted}];
  if accepted then r.accepted_revision <- Some revision;
  transition r (if accepted then "accettazione" else "rifiuto") (if accepted then "approvata" else "ricevuta"); json_response (repair_json r)
let post_assign req = let r = find_repair (param req) in body req >>= fun j ->
  let id = integer j "technician_id" in if id <= 0 then bad "technician_id must be positive";
  let t = find_technician id in require r "approvata";
  if t.active_repair_id <> None then conflict "Technician is busy";
  if r.technician_id <> None then conflict "Repair already has a technician";
  r.technician_id <- Some id; t.active_repair_id <- Some r.id; transition r "assegnazione" "in_lavorazione"; json_response (repair_json r)
let post_intervention req = let r = find_repair (param req) in body req >>= fun j ->
  let description = text j "description" and minutes = integer j "minutes" in
  if minutes <= 0 then bad "minutes must be positive";
  ignore (List.fold_left (fun sum (i : intervention) -> add_checked sum i.minutes) minutes r.interventions);
  require r "in_lavorazione"; let i = {description; minutes} in
  r.interventions <- r.interventions @ [i]; json_response ~status:`Created (intervention_json i)
let start_test req = let r = find_repair (param req) in require r "in_lavorazione";
  if List.length r.interventions <= r.interventions_at_last_test then conflict "A new intervention is required before testing";
  transition r "avvio_collaudo" "in_collaudo"; json_response (repair_json r)
let post_test req = let r = find_repair (param req) in body req >>= fun j ->
  let passed = boolean j "passed" and note = text j "note" in require r "in_collaudo";
  let t = match r.technician_id with Some id -> find_technician id | None -> conflict "No assigned technician" in
  if t.active_repair_id <> Some r.id then conflict "Technician assignment is inconsistent";
  r.tests <- r.tests @ [{passed; note}]; r.interventions_at_last_test <- List.length r.interventions;
  if passed then t.active_repair_id <- None;
  transition r (if passed then "collaudo_positivo" else "collaudo_negativo") (if passed then "pronta" else "in_lavorazione"); json_response (repair_json r)
let collect req = let r = find_repair (param req) in require r "pronta";
  let revision = match r.accepted_revision with Some n -> n | None -> conflict "No accepted quote" in
  let quote = match List.find_opt (fun (q : quote) -> q.revision = revision) r.quotes with Some q -> q | None -> conflict "Accepted quote not found" in
  let minutes = List.fold_left (fun sum (i : intervention) -> add_checked sum i.minutes) 0 r.interventions in
  transition r "ritiro" "ritirata";
  json_response (obj ["repair_id", int r.id; "accepted_revision", int revision; "total_cents", int quote.total; "total_minutes", int minutes; "interventions", array intervention_json r.interventions])
let dashboard _req =
  let counts = List.map (fun state -> state, int (Hashtbl.fold (fun _ (r : repair) n -> if r.state = state then n + 1 else n) repairs 0)) states in
  let techs = Hashtbl.fold (fun _ t acc -> t :: acc) technicians [] |> List.sort (fun (a : technician) (b : technician) -> compare a.id b.id) in
  json_response (obj ["counts_by_state", obj counts; "technicians", array technician_json techs])
let route f req = handle (fun () -> f req)
let () =
  Dream.run ~interface:"0.0.0.0" ~port:8080
  @@ Dream.logger
  @@ Dream.router [
    Dream.post "/repairs" (route post_repair);
    Dream.get "/repairs/:id" (route (fun req -> json_response (repair_json (find_repair (param req)))));
    Dream.post "/repairs/:id/quotes" (route post_quote);
    Dream.post "/repairs/:id/decision" (route post_decision);
    Dream.post "/technicians" (route post_technician);
    Dream.post "/repairs/:id/assign" (route post_assign);
    Dream.post "/repairs/:id/interventions" (route post_intervention);
    Dream.post "/repairs/:id/start-test" (route start_test);
    Dream.post "/repairs/:id/test-result" (route post_test);
    Dream.post "/repairs/:id/collect" (route collect);
    Dream.get "/dashboard" (route dashboard);
    Dream.any "/**" (fun _ -> json_response ~status:`Not_Found (obj ["error", str "Route not found"]))
  ]

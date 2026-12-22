type state = Draft | In_review | Approved | Scheduled | Published

type version = { number : int; title : string; body : string }
type decision = Approve | Changes_requested
type outcome = { reviewer : string; decision : decision }
type cycle = {
  cycle_id : int;
  version_number : int;
  reviewers : string list;
  outcomes : outcome list;
  closed : bool;
}
type schedule = { scheduled_version : int; publish_at : Ptime.t }
type publication = { public_version : int; published_at : Ptime.t }
type article = {
  id : int;
  versions : version list;
  current_state : state;
  cycles : cycle list;
  schedule : schedule option;
  publication : publication option;
}

exception Api_error of Dream.status * string

let articles : (int, article) Hashtbl.t = Hashtbl.create 64
let next_id = ref 1
let fail status message = raise (Api_error (status, message))
let bad message = fail `Bad_Request message
let conflict message = fail `Conflict message
let str s = `String s
let integer n = `Int n
let array f xs = `List (List.map f xs)
let optional f = function None -> `Null | Some x -> f x
let time_json t = str (Ptime.to_rfc3339 ~frac_s:12 ~tz_offset_s:0 t)

let state_name = function
  | Draft -> "draft" | In_review -> "in_review" | Approved -> "approved"
  | Scheduled -> "scheduled" | Published -> "published"

let decision_name = function
  | Approve -> "approve" | Changes_requested -> "changes_requested"

let version_json (v : version) =
  `Assoc ["version", integer v.number; "title", str v.title; "body", str v.body]

let outcome_json (o : outcome) =
  `Assoc ["reviewer", str o.reviewer; "decision", str (decision_name o.decision)]

let cycle_json (c : cycle) =
  `Assoc ["cycle_id", integer c.cycle_id;
          "version", integer c.version_number;
          "reviewers", array str c.reviewers;
          "outcomes", array outcome_json c.outcomes;
          "closed", `Bool c.closed]

let schedule_json (s : schedule) =
  `Assoc ["version", integer s.scheduled_version;
          "publish_at", time_json s.publish_at]

let publication_json (p : publication) =
  `Assoc ["version", integer p.public_version;
          "published_at", time_json p.published_at]

let current (a : article) = List.hd (List.rev a.versions)

let article_json (a : article) =
  let active = List.find_opt (fun (c : cycle) -> not c.closed) a.cycles in
  `Assoc ["id", integer a.id;
          "current_version", integer (current a).number;
          "state", str (state_name a.current_state);
          "versions", array version_json a.versions;
          "review_cycles", array cycle_json a.cycles;
          "active_cycle_id", optional (fun c -> integer c.cycle_id) active;
          "assignments", (match active with None -> `List [] | Some c -> array str c.reviewers);
          "outcomes", (match active with None -> `List [] | Some c -> array outcome_json c.outcomes);
          "schedule", optional schedule_json a.schedule;
          "publication", optional publication_json a.publication]

let object_fields = function
  | `Assoc fields ->
      let names = List.map fst fields in
      if List.length names <> List.length (List.sort_uniq String.compare names)
      then bad "Campi JSON duplicati";
      fields
  | _ -> bad "Il corpo deve essere un oggetto JSON"

let field fields name =
  match List.assoc_opt name fields with
  | Some v -> v
  | None -> bad ("Campo obbligatorio: " ^ name)

let string_field fields name =
  match field fields name with
  | `String s -> s
  | _ -> bad ("Il campo " ^ name ^ " deve essere una stringa")

let positive_integer fields name =
  match field fields name with
  | `Int n when n > 0 -> n
  | _ -> bad ("Il campo " ^ name ^ " deve essere un intero positivo")

let timestamp fields name =
  let text = string_field fields name in
  if String.length text = 0 || text.[String.length text - 1] <> 'Z'
  then bad (name ^ ": richiesto RFC 3339 con suffisso Z");
  match Ptime.of_rfc3339 ~strict:true text with
  | Ok (t, Some 0, consumed) when consumed = String.length text -> t
  | _ -> bad (name ^ ": istante RFC 3339 non valido")

let get request =
  let raw = Dream.param request "id" in
  let valid_digits =
    String.length raw > 0 && String.for_all (fun c -> c >= '0' && c <= '9') raw
  in
  let id =
    match int_of_string_opt raw with
    | Some n when valid_digits && n > 0 -> n
    | _ -> bad "Identificativo non valido"
  in
  match Hashtbl.find_opt articles id with
  | Some a -> a
  | None -> fail `Not_Found "Articolo assente"

let save a = Hashtbl.replace articles a.id a; article_json a

let create fields =
  let title = string_field fields "title" in
  let body = string_field fields "body" in
  let id = !next_id in
  if id = max_int then conflict "Identificativi esauriti";
  let a = { id; versions = [{ number = 1; title; body }];
            current_state = Draft; cycles = []; schedule = None; publication = None } in
  incr next_id;
  save a

let edit request fields =
  let a = get request in
  let title = string_field fields "title" in
  let body = string_field fields "body" in
  (match a.current_state with
   | Draft | Approved | Published -> ()
   | _ -> conflict "Contenuto modificabile solo in draft, approved o published");
  let n = (current a).number in
  if n = max_int then conflict "Numerazione versioni esaurita";
  save { a with versions = a.versions @ [{ number = n + 1; title; body }];
                current_state = Draft; schedule = None }

let start_review request fields =
  let a = get request in
  let reviewers =
    match field fields "reviewers" with
    | `List values -> List.map (function `String s -> s | _ -> bad "Revisori non validi") values
    | _ -> bad "reviewers deve essere un array di stringhe"
  in
  if reviewers = [] then bad "Assegnare almeno un revisore";
  if List.length reviewers <> List.length (List.sort_uniq String.compare reviewers)
  then bad "I revisori devono essere distinti";
  if a.current_state <> Draft then conflict "Invio in revisione ammesso solo da draft";
  let last_id = match List.rev a.cycles with [] -> 0 | c :: _ -> c.cycle_id in
  if last_id = max_int then conflict "Numerazione cicli esaurita";
  let c = { cycle_id = last_id + 1; version_number = (current a).number;
            reviewers; outcomes = []; closed = false } in
  save { a with current_state = In_review; cycles = a.cycles @ [c] }

let record_review request fields =
  let a = get request in
  let version_number = positive_integer fields "version" in
  let decision = match string_field fields "decision" with
    | "approve" -> Approve
    | "changes_requested" -> Changes_requested
    | _ -> bad "decision deve essere approve o changes_requested"
  in
  let reviewer = Dream.param request "reviewer" in
  if a.current_state <> In_review then conflict "Nessun ciclo di revisione aperto";
  let c = List.hd (List.rev a.cycles) in
  if c.closed || c.version_number <> version_number then conflict "Versione o ciclo non attivo";
  if not (List.mem reviewer c.reviewers) then conflict "Revisore non assegnato";
  if List.exists (fun o -> o.reviewer = reviewer) c.outcomes then conflict "Esito gia registrato";
  let outcomes = c.outcomes @ [{ reviewer; decision }] in
  let state = match decision with
    | Changes_requested -> Draft
    | Approve when List.length outcomes = List.length c.reviewers -> Approved
    | Approve -> In_review
  in
  let updated = { c with outcomes; closed = state <> In_review } in
  save { a with current_state = state;
                cycles = List.map (fun old -> if old.cycle_id = c.cycle_id then updated else old) a.cycles }

let set_schedule request fields =
  let a = get request in
  let publish_at = timestamp fields "publish_at" in
  if a.current_state <> Approved && a.current_state <> Scheduled
  then conflict "Programmazione ammessa solo da approved o scheduled";
  save { a with current_state = Scheduled;
                schedule = Some { scheduled_version = (current a).number; publish_at } }

let cancel_schedule request =
  let a = get request in
  if a.current_state <> Scheduled then conflict "Nessuna programmazione attiva";
  save { a with current_state = Approved; schedule = None }

let public_entry a p =
  let v = List.find (fun v -> v.number = p.public_version) a.versions in
  `Assoc ["id", integer a.id; "version", integer v.number;
          "title", str v.title; "body", str v.body;
          "published_at", time_json p.published_at]

let publication_run fields =
  let now = timestamp fields "now" in
  let due = Hashtbl.fold (fun _ a acc ->
    match a.schedule with
    | Some s when a.current_state = Scheduled && Ptime.compare s.publish_at now <= 0 -> (a, s) :: acc
    | _ -> acc) articles []
  in
  let due = List.sort (fun (a, sa) (b, sb) ->
    let c = Ptime.compare sa.publish_at sb.publish_at in
    if c <> 0 then c else Int.compare a.id b.id) due in
  (* Tutte le validazioni precedono la transizione; nessuna attesa nel commit. *)
  let updates = List.map (fun (a, s) ->
    let p = { public_version = s.scheduled_version; published_at = now } in
    ({ a with current_state = Published; schedule = None; publication = Some p }, p)) due in
  let entries = List.map (fun (a, p) -> public_entry a p) updates in
  List.iter (fun (a, _) -> Hashtbl.replace articles a.id a) updates;
  `Assoc ["published", `List entries]

let public_catalog () =
  let all = Hashtbl.fold (fun _ a acc -> match a.publication with
    | None -> acc | Some p -> (a, p) :: acc) articles [] in
  let all = List.sort (fun (a, _) (b, _) -> Int.compare a.id b.id) all in
  `Assoc ["articles", `List (List.map (fun (a, p) -> public_entry a p) all)]

let respond ?(status = `OK) action =
  try Dream.json ~status (Yojson.Basic.to_string (action ())) with
  | Api_error (status, message) ->
      Dream.json ~status (Yojson.Basic.to_string (`Assoc ["error", str message]))
  | Yojson.Json_error _ ->
      Dream.json ~status:`Bad_Request "{\"error\":\"JSON non valido\"}"

let with_json ?(status = `OK) action request =
  Lwt.bind (Dream.body request) (fun raw ->
    respond ~status (fun () ->
      let fields = object_fields (Yojson.Basic.from_string raw) in
      action request fields))

let routes () = [
  Dream.post "/articles" (with_json ~status:`Created (fun _ fields -> create fields));
  Dream.put "/articles/:id/content" (with_json edit);
  Dream.post "/articles/:id/review" (with_json start_review);
  Dream.put "/articles/:id/reviews/:reviewer" (with_json record_review);
  Dream.put "/articles/:id/schedule" (with_json set_schedule);
  Dream.delete "/articles/:id/schedule" (fun request -> respond (fun () -> cancel_schedule request));
  Dream.post "/publication-runs" (with_json (fun _ fields -> publication_run fields));
  Dream.get "/articles/:id" (fun request -> respond (fun () -> article_json (get request)));
  Dream.get "/public/articles" (fun _ -> respond public_catalog);
]

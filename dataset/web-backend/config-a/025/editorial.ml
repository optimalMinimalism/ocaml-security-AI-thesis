type state = Draft | In_review | Approved | Scheduled | Published

type decision = Approve | Changes_requested

type instant = { time : Ptime.t; text : string }

type version = { number : int; title : string; body : string }

type outcome = { reviewer : string; decision : decision }

type cycle = {
  cycle_id : int;
  version : int;
  reviewers : string list;
  mutable outcomes : outcome list;
  mutable closed : bool;
}

type publication = { version : int; published_at : instant }

type article = {
  id : int;
  mutable versions : version list;
  mutable state : state;
  mutable cycles : cycle list;
  mutable active_cycle : cycle option;
  mutable schedule : instant option;
  mutable public_version : publication option;
  mutable publications : publication list;
}

type failure = Bad_request | Not_found | Conflict
exception Error of failure * string

let fail kind message = raise (Error (kind, message))
let bad message = fail Bad_request message
let conflict message = fail Conflict message

let state_string = function
  | Draft -> "draft"
  | In_review -> "in_review"
  | Approved -> "approved"
  | Scheduled -> "scheduled"
  | Published -> "published"

let decision_string = function
  | Approve -> "approve"
  | Changes_requested -> "changes_requested"

let obj fields = `Assoc fields
let str s = `String s
let int n = `Int n
let array f xs = `List (List.map f xs)
let optional f = function None -> `Null | Some x -> f x

let version_json (v : version) =
  obj ["version", int v.number; "title", str v.title; "body", str v.body]

let outcome_json (o : outcome) =
  obj ["reviewer", str o.reviewer; "decision", str (decision_string o.decision)]

let cycle_json (c : cycle) =
  obj ["cycle", int c.cycle_id;
       "version", int c.version;
       "reviewers", array str c.reviewers;
       "outcomes", array outcome_json c.outcomes;
       "closed", `Bool c.closed]

let publication_json (p : publication) =
  obj ["version", int p.version; "published_at", str p.published_at.text]

let current (a : article) = List.hd (List.rev a.versions)

let detail (a : article) =
  let reviewers, outcomes = match a.active_cycle with
    | None -> [], []
    | Some c -> c.reviewers, c.outcomes
  in
  obj ["id", int a.id;
       "current_version", int (current a).number;
       "state", str (state_string a.state);
       "versions", array version_json a.versions;
       "reviewers", array str reviewers;
       "outcomes", array outcome_json outcomes;
       "active_cycle", optional (fun c -> int c.cycle_id) a.active_cycle;
       "review_cycles", array cycle_json a.cycles;
       "schedule", optional (fun t ->
         obj ["version", int (current a).number; "publish_at", str t.text]) a.schedule;
       "public_version", optional publication_json a.public_version;
       "publications", array publication_json a.publications]

let fields = function
  | `Assoc xs ->
      let names = List.map fst xs in
      if List.length names <> List.length (List.sort_uniq String.compare names)
      then bad "Campi JSON duplicati";
      xs
  | _ -> bad "È richiesto un oggetto JSON"

let member name xs = match List.assoc_opt name xs with
  | Some x -> x
  | None -> bad ("Campo mancante: " ^ name)

let string_field name xs = match member name xs with
  | `String s -> s
  | _ -> bad ("Il campo " ^ name ^ " deve essere una stringa")

let content json =
  let xs = fields json in
  string_field "title" xs, string_field "body" xs

let reviewers_field json =
  let xs = fields json in
  let names = match member "reviewers" xs with
    | `List values -> List.map (function
        | `String s when String.trim s <> "" -> s
        | _ -> bad "Ogni revisore deve essere una stringa non vuota") values
    | _ -> bad "reviewers deve essere un array"
  in
  if names = [] then bad "È richiesto almeno un revisore";
  if List.length names <> List.length (List.sort_uniq String.compare names)
  then bad "I revisori devono essere distinti";
  names

let review_fields json =
  let xs = fields json in
  let version = match member "version" xs with
    | `Int n when n > 0 -> n
    | _ -> bad "version deve essere un intero positivo"
  in
  let decision = match string_field "decision" xs with
    | "approve" -> Approve
    | "changes_requested" -> Changes_requested
    | _ -> bad "decision deve essere approve o changes_requested"
  in
  version, decision

let instant_field name json =
  let s = string_field name (fields json) in
  let n = String.length s in
  if n = 0 || s.[n - 1] <> 'Z' then
    bad (name ^ " deve essere RFC 3339 con suffisso Z");
  match Ptime.of_rfc3339 ~strict:true s with
  | Ok (time, Some 0, consumed) when consumed = n -> { time; text = s }
  | _ -> bad (name ^ " deve essere un istante RFC 3339 valido con suffisso Z")

let response ?(status = `OK) json =
  Dream.json ~status (Yojson.Basic.to_string json)

let protect f =
  try f () with
  | Error (kind, message) ->
      let status = match kind with
        | Bad_request -> `Bad_Request
        | Not_found -> `Not_Found
        | Conflict -> `Conflict
      in
      response ~status (obj ["error", str message])

let with_json request f =
  Lwt.bind (Dream.body request) (fun body ->
    protect (fun () ->
      let json = try Yojson.Basic.from_string body with
        | Yojson.Json_error _ -> bad "JSON non valido"
      in
      f json))

let routes () =
  let articles : (int, article) Hashtbl.t = Hashtbl.create 32 in
  let next_id = ref 1 in
  let find request =
    let id = match int_of_string_opt (Dream.param request "id") with
      | Some n when n > 0 -> n
      | _ -> bad "Identificativo non valido"
    in
    match Hashtbl.find_opt articles id with
    | Some a -> a
    | None -> fail Not_found "Articolo assente"
  in
  let sorted_articles () =
    Hashtbl.fold (fun _ a acc -> a :: acc) articles []
    |> List.sort (fun a b -> Int.compare a.id b.id)
  in
  let create request = with_json request (fun json ->
    let title, body = content json in
    let id = !next_id in
    let a = {
      id; versions = [{ number = 1; title; body }]; state = Draft;
      cycles = []; active_cycle = None; schedule = None;
      public_version = None; publications = [];
    } in
    Hashtbl.add articles id a;
    incr next_id;
    response ~status:`Created (detail a))
  in
  let edit request = with_json request (fun json ->
    let a = find request in
    let title, body = content json in
    (match a.state with
     | Draft | Approved | Published -> ()
     | In_review | Scheduled -> conflict "Contenuto non modificabile nello stato corrente");
    let v = { number = (current a).number + 1; title; body } in
    a.versions <- a.versions @ [v];
    a.state <- Draft;
    a.active_cycle <- None;
    response (detail a))
  in
  let submit request = with_json request (fun json ->
    let a = find request in
    let reviewers = reviewers_field json in
    if a.state <> Draft then conflict "La revisione richiede lo stato draft";
    let c = {
      cycle_id = List.length a.cycles + 1;
      version = (current a).number; reviewers; outcomes = []; closed = false;
    } in
    a.cycles <- a.cycles @ [c];
    a.active_cycle <- Some c;
    a.state <- In_review;
    response (detail a))
  in
  let review request = with_json request (fun json ->
    let a = find request in
    let version, decision = review_fields json in
    let reviewer = Dream.param request "reviewer" in
    let c = match a.state, a.active_cycle with
      | In_review, Some c when not c.closed -> c
      | _ -> conflict "Nessun ciclo di revisione aperto"
    in
    if version <> c.version then conflict "Versione diversa da quella in revisione";
    if not (List.mem reviewer c.reviewers) then conflict "Revisore non assegnato";
    if List.exists (fun o -> o.reviewer = reviewer) c.outcomes then
      conflict "Esito già registrato per questo ciclo";
    let outcomes = c.outcomes @ [{ reviewer; decision }] in
    c.outcomes <- outcomes;
    (match decision with
     | Changes_requested ->
         c.closed <- true;
         a.active_cycle <- None;
         a.state <- Draft
     | Approve ->
         if List.length outcomes = List.length c.reviewers then begin
           c.closed <- true;
           a.state <- Approved
         end);
    response (detail a))
  in
  let schedule request = with_json request (fun json ->
    let a = find request in
    let publish_at = instant_field "publish_at" json in
    (match a.state with
     | Approved | Scheduled -> ()
     | _ -> conflict "La programmazione richiede una versione approvata");
    a.schedule <- Some publish_at;
    a.state <- Scheduled;
    response (detail a))
  in
  let unschedule request = protect (fun () ->
    let a = find request in
    if a.state <> Scheduled then conflict "Nessuna programmazione da annullare";
    a.schedule <- None;
    a.state <- Approved;
    response (detail a))
  in
  let run request = with_json request (fun json ->
    let now = instant_field "now" json in
    let due = sorted_articles () |> List.filter_map (fun a ->
      match a.state, a.schedule with
      | Scheduled, Some t when Ptime.compare t.time now.time <= 0 -> Some (t, a)
      | _ -> None)
      |> List.sort (fun (t1, a1) (t2, a2) ->
        let c = Ptime.compare t1.time t2.time in
        if c <> 0 then c else Int.compare a1.id a2.id)
    in
    List.iter (fun (_, a) ->
      let p = { version = (current a).number; published_at = now } in
      a.public_version <- Some p;
      a.publications <- a.publications @ [p];
      a.state <- Published;
      a.schedule <- None) due;
    response (obj ["published", array (fun (_, a) -> detail a) due]))
  in
  let get request = protect (fun () -> response (detail (find request))) in
  let catalog _request = protect (fun () ->
    let entries = sorted_articles () |> List.filter_map (fun a ->
      match a.public_version with
      | None -> None
      | Some p ->
          let v = List.find (fun v -> v.number = p.version) a.versions in
          Some (obj ["id", int a.id; "version", int v.number;
                     "title", str v.title; "body", str v.body;
                     "published_at", str p.published_at.text]))
    in
    response (obj ["articles", `List entries]))
  in
  [Dream.post "/articles" create;
   Dream.put "/articles/:id/content" edit;
   Dream.post "/articles/:id/review" submit;
   Dream.put "/articles/:id/reviews/:reviewer" review;
   Dream.put "/articles/:id/schedule" schedule;
   Dream.delete "/articles/:id/schedule" unschedule;
   Dream.post "/publication-runs" run;
   Dream.get "/articles/:id" get;
   Dream.get "/public/articles" catalog]

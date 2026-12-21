type state = Draft | In_review | Approved | Scheduled | Published

type version = { number : int; title : string; body : string }
type decision = Approve | Changes_requested
type cycle = {
  version : int;
  reviewers : string list;
  mutable outcomes : (string * decision) list;
  mutable closed : bool;
}
type publication = { version : version; published_at : Ptime.t }
type article = {
  id : int;
  mutable versions : version list;
  mutable state : state;
  mutable cycles : cycle list;
  mutable schedule : Ptime.t option;
  mutable public : publication option;
}

let articles : (int, article) Hashtbl.t = Hashtbl.create 32
let next_id = ref 1

exception Bad of string
exception Conflict of string
exception Missing

let state_name = function
  | Draft -> "draft" | In_review -> "in_review" | Approved -> "approved"
  | Scheduled -> "scheduled" | Published -> "published"
let decision_name = function Approve -> "approve" | Changes_requested -> "changes_requested"
let time_json t = `String (Ptime.to_rfc3339 ~tz_offset_s:0 t)
let option_json f = function None -> `Null | Some x -> f x
let current a = List.hd a.versions
let version_json v = `Assoc ["number", `Int v.number; "title", `String v.title; "body", `String v.body]
let cycle_json c =
  `Assoc ["version", `Int c.version;
          "reviewers", `List (List.map (fun x -> `String x) c.reviewers);
          "outcomes", `List (List.map (fun (reviewer, decision) ->
            `Assoc ["reviewer", `String reviewer; "decision", `String (decision_name decision)]) c.outcomes);
          "closed", `Bool c.closed]
let public_json a p =
  `Assoc ["id", `Int a.id; "version", `Int p.version.number;
          "title", `String p.version.title; "body", `String p.version.body;
          "published_at", time_json p.published_at]
let article_json a =
  `Assoc ["id", `Int a.id; "current_version", `Int (current a).number;
          "state", `String (state_name a.state);
          "versions", `List (List.map version_json (List.rev a.versions));
          "review_cycles", `List (List.map cycle_json (List.rev a.cycles));
          "publish_at", option_json time_json a.schedule;
          "public", option_json (public_json a) a.public]

let field name = function
  | `Assoc xs -> (match List.assoc_opt name xs with Some x -> x | None -> raise (Bad ("missing " ^ name)))
  | _ -> raise (Bad "expected JSON object")
let string_field name json = match field name json with
  | `String s when s <> "" -> s
  | _ -> raise (Bad ("invalid " ^ name))
let int_field name json = match field name json with
  | `Int n when n > 0 -> n
  | _ -> raise (Bad ("invalid " ^ name))
let parse_time s =
  if String.length s = 0 || s.[String.length s - 1] <> 'Z' then raise (Bad "timestamp must end in Z");
  match Ptime.of_rfc3339 s with
  | Ok (t, Some 0, consumed) when consumed = String.length s -> t
  | _ -> raise (Bad "invalid RFC 3339 timestamp")
let time_field name json = parse_time (string_field name json)
let find req =
  let raw = Dream.param req "id" in
  let id = match int_of_string_opt raw with Some n when n > 0 -> n | _ -> raise (Bad "invalid article id") in
  match Hashtbl.find_opt articles id with Some a -> a | None -> raise Missing
let ensure condition message = if not condition then raise (Conflict message)
let respond ?(status = `OK) json =
  Dream.respond ~status ~headers:["Content-Type", "application/json"] (Yojson.Basic.to_string json)
let error status message = respond ~status (`Assoc ["error", `String message])
let protect f req =
  Lwt.catch (fun () -> f req) (function
    | Bad s -> error `Bad_Request s
    | Conflict s -> error `Conflict s
    | Missing -> error `Not_Found "article not found"
    | Yojson.Json_error _ -> error `Bad_Request "invalid JSON"
    | exn -> Lwt.fail exn)
let body req f = Dream.body req |> Lwt.map Yojson.Basic.from_string |> Lwt.bind f

let create req = body req (fun json ->
  let title = string_field "title" json in
  let text = string_field "body" json in
  let id = !next_id in
  let a = { id; versions = [{ number = 1; title; body = text }]; state = Draft;
            cycles = []; schedule = None; public = None } in
  incr next_id; Hashtbl.add articles id a;
  respond ~status:`Created (article_json a))
let update req =
  let a = find req in
  body req (fun json ->
    let title = string_field "title" json in
    let text = string_field "body" json in
    ensure (a.state = Draft || a.state = Approved || a.state = Published) "content cannot be changed in this state";
    let v = { number = (current a).number + 1; title; body = text } in
    a.versions <- v :: a.versions; a.state <- Draft;
    respond (article_json a))
let start_review req =
  let a = find req in
  body req (fun json ->
    let reviewers = match field "reviewers" json with
      | `List xs -> List.map (function `String s when s <> "" -> s | _ -> raise (Bad "invalid reviewer")) xs
      | _ -> raise (Bad "invalid reviewers") in
    if reviewers = [] || List.length (List.sort_uniq String.compare reviewers) <> List.length reviewers
    then raise (Bad "reviewers must be nonempty and distinct");
    ensure (a.state = Draft) "review can only start from draft";
    let c = { version = (current a).number; reviewers; outcomes = []; closed = false } in
    a.cycles <- c :: a.cycles; a.state <- In_review;
    respond (article_json a))
let review req =
  let a = find req in
  body req (fun json ->
    let version = int_field "version" json in
    let decision = match string_field "decision" json with
      | "approve" -> Approve | "changes_requested" -> Changes_requested
      | _ -> raise (Bad "invalid decision") in
    let reviewer = Dream.param req "reviewer" in
    ensure (a.state = In_review) "no active review";
    let c = List.hd a.cycles in
    ensure (version = c.version) "wrong version";
    ensure (List.mem reviewer c.reviewers) "reviewer not assigned";
    ensure (not (List.mem_assoc reviewer c.outcomes)) "reviewer already responded";
    c.outcomes <- c.outcomes @ [reviewer, decision];
    (match decision with
     | Changes_requested -> c.closed <- true; a.state <- Draft
     | Approve when List.length c.outcomes = List.length c.reviewers -> c.closed <- true; a.state <- Approved
     | Approve -> ());
    respond (article_json a))
let schedule req =
  let a = find req in
  body req (fun json ->
    let time = time_field "publish_at" json in
    ensure (a.state = Approved || a.state = Scheduled) "article is not approved or scheduled";
    a.schedule <- Some time; a.state <- Scheduled;
    respond (article_json a))
let cancel req =
  let a = find req in
  ensure (a.state = Scheduled) "article is not scheduled";
  a.schedule <- None; a.state <- Approved;
  respond (article_json a)
let run req = body req (fun json ->
  let now = time_field "now" json in
  let due = Hashtbl.fold (fun _ a acc -> match a.schedule with
    | Some t when a.state = Scheduled && Ptime.compare t now <= 0 -> (t, a) :: acc
    | _ -> acc) articles [] in
  let due = List.sort (fun (ta, a) (tb, b) ->
    let c = Ptime.compare ta tb in if c <> 0 then c else Int.compare a.id b.id) due in
  let published = List.map (fun (_, a) ->
    let p = { version = current a; published_at = now } in
    a.public <- Some p; a.schedule <- None; a.state <- Published;
    public_json a p) due in
  respond (`Assoc ["published", `List published]))
let detail req = respond (article_json (find req))
let catalog _req =
  let entries = Hashtbl.fold (fun _ a acc -> match a.public with
    | None -> acc | Some p -> (a.id, public_json a p) :: acc) articles [] in
  let entries = List.sort (fun (a, _) (b, _) -> Int.compare a b) entries in
  respond (`List (List.map snd entries))
let routes () = [
  Dream.post "/articles" (protect create);
  Dream.put "/articles/:id/content" (protect update);
  Dream.post "/articles/:id/review" (protect start_review);
  Dream.put "/articles/:id/reviews/:reviewer" (protect review);
  Dream.put "/articles/:id/schedule" (protect schedule);
  Dream.delete "/articles/:id/schedule" (protect cancel);
  Dream.post "/publication-runs" (protect run);
  Dream.get "/articles/:id" (protect detail);
  Dream.get "/public/articles" (protect catalog)
]

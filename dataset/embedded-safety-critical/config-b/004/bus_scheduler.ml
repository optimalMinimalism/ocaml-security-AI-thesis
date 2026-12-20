module Ids = Set.Make (String)

type request = {
  id : string;
  priority : int;
  release : int64;
  duration : int64;
  deadline : int64;
}

type command =
  | Submit of { at : int64; request : request }
  | Cancel of { at : int64; id : string }
  | Advance of int64

type event =
  | Started of string * int64
  | Completed of string * int64
  | Expired of string * int64
  | Cancelled of string * int64

type active = {
  request : request;
  started_at : int64;
  completes_at : int64;
}

type bus_state = Idle | Busy

type snapshot = {
  now : int64;
  bus : bus_state;
  active : active option;
  waiting : request list;
}

type outcome = {
  events : event list;
  cancelled : bool option;
}

type error =
  | Negative_timestamp of int64
  | Regressive_time of { current : int64; requested : int64 }
  | Invalid_request of { id : string; reason : string }
  | Reused_identifier of string

type queued = { req : request; expires_at : int64 }

type t = {
  clock : int64;
  running : active option;
  queue : queued list;
  used : Ids.t;
}

let create () =
  { clock = 0L; running = None; queue = []; used = Ids.empty }

let snapshot (s : t) : snapshot =
  { now = s.clock;
    bus = (match s.running with None -> Idle | Some _ -> Busy);
    active = s.running;
    waiting = List.map (fun q -> q.req) s.queue }

let timestamp = function
  | Submit { at; _ } | Cancel { at; _ } -> at
  | Advance at -> at

let validate s command =
  let at = timestamp command in
  if at < 0L then Error (Negative_timestamp at)
  else if at < s.clock then
    Error (Regressive_time { current = s.clock; requested = at })
  else
    match command with
    | Advance _ | Cancel _ -> Ok ()
    | Submit { request = r; _ } ->
        let invalid reason = Error (Invalid_request { id = r.id; reason }) in
        if Ids.mem r.id s.used then Error (Reused_identifier r.id)
        else if r.release < at then invalid "rilascio antecedente al comando"
        else if r.duration <= 0L then invalid "durata non positiva"
        else if r.release > Int64.sub Int64.max_int r.duration then
          invalid "rilascio + durata non rappresentabile con int64"
        else Ok ()

let queued r =
  let earliest_finish = Int64.add r.release r.duration in
  let expires_at =
    if earliest_finish > r.deadline then r.release
    else Int64.succ (Int64.sub r.deadline r.duration)
  in
  { req = r; expires_at }

let preferred a b =
  let p = Int.compare a.req.priority b.req.priority in
  p < 0 || (p = 0 && a.req.deadline < b.req.deadline)

(* La scansione stabile conserva l'ordine di inserimento nei pareggi. *)
let choose now queue =
  List.fold_left
    (fun best q ->
      if q.req.release > now then best
      else
        match best with
        | None -> Some q
        | Some previous -> if preferred q previous then Some q else best)
    None queue

(* L'accumulatore degli eventi è mantenuto in ordine inverso. *)
let settle s events =
  let s, events =
    match s.running with
    | Some a when a.completes_at <= s.clock ->
        { s with running = None }, Completed (a.request.id, s.clock) :: events
    | _ -> s, events
  in
  let retained, events =
    List.fold_left
      (fun (retained, events) q ->
        if q.expires_at <= s.clock then
          retained, Expired (q.req.id, s.clock) :: events
        else q :: retained, events)
      ([], events) s.queue
  in
  let s = { s with queue = List.rev retained } in
  match s.running with
  | Some _ -> s, events
  | None ->
      match choose s.clock s.queue with
      | None -> s, events
      | Some q ->
          (* Una richiesta superstite e rilasciata è ancora fattibile;
             pertanto questa somma è rappresentabile. *)
          let a =
            { request = q.req;
              started_at = s.clock;
              completes_at = Int64.add s.clock q.req.duration }
          in
          let queue = List.filter (fun x -> x.req.id <> q.req.id) s.queue in
          { s with queue; running = Some a },
          Started (q.req.id, s.clock) :: events

let next_instant s target =
  let consider best time =
    if time > s.clock && time < best then time else best
  in
  let next =
    match s.running with
    | None -> target
    | Some a -> consider target a.completes_at
  in
  List.fold_left
    (fun best q -> consider (consider best q.req.release) q.expires_at)
    next s.queue

let advance s target =
  let rec loop s events =
    if s.clock = target then settle s events
    else
      let next = next_instant s target in
      let s, events = settle { s with clock = next } events in
      if next = target then s, events else loop s events
  in
  loop s []

let step s command =
  match validate s command with
  | Error error -> Error error
  | Ok () ->
      let s, events = advance s (timestamp command) in
      let s, events, cancelled =
        match command with
        | Advance _ -> s, events, None
        | Submit { request; _ } ->
            let s =
              { s with
                queue = s.queue @ [queued request];
                used = Ids.add request.id s.used }
            in
            let s, events = settle s events in
            s, events, None
        | Cancel { id; _ } ->
            let found = List.exists (fun q -> q.req.id = id) s.queue in
            let s, events =
              if found then
                { s with queue = List.filter (fun q -> q.req.id <> id) s.queue },
                Cancelled (id, s.clock) :: events
              else s, events
            in
            let s, events = settle s events in
            s, events, Some found
      in
      Ok (s, { events = List.rev events; cancelled })

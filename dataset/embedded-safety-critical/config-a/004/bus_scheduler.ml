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
  | Regressive_time of { current : int64; supplied : int64 }
  | Invalid_request of { id : string; reason : string }
  | Reused_identifier of string

type t = {
  clock : int64;
  running : active option;
  queue : request list;
  seen : Ids.t;
}

let create () =
  { clock = 0L; running = None; queue = []; seen = Ids.empty }

let snapshot (s : t) : snapshot =
  { now = s.clock;
    bus = (match s.running with None -> Idle | Some _ -> Busy);
    active = s.running;
    waiting = s.queue }

let timestamp = function
  | Submit { at; _ } | Cancel { at; _ } -> at
  | Advance at -> at

let validate_request at (r : request) =
  let invalid reason = Error (Invalid_request { id = r.id; reason }) in
  if r.release < 0L then invalid "release negativo"
  else if r.release < at then invalid "release precedente al comando"
  else if r.duration <= 0L then invalid "duration deve essere positiva"
  else if r.deadline < 0L then invalid "deadline negativo"
  else if r.release > Int64.sub Int64.max_int r.duration then
    invalid "release + duration non rappresentabile con int64"
  else Ok ()

(* Il primo istante non fattibile è deadline-duration+1, limitato
   inferiormente dal rilascio. Il ramo evita sottrazioni negative e
   overflow; duration è strettamente positiva. *)
let expires_at (r : request) =
  if r.duration > r.deadline then r.release
  else
    Int64.max r.release
      (Int64.succ (Int64.sub r.deadline r.duration))

let better (a : request) (b : request) =
  let c = Int.compare a.priority b.priority in
  c < 0 || (c = 0 && a.deadline < b.deadline)

(* Gli eventi sono accumulati al contrario. La scansione della coda
   conserva l'ordine di inserimento anche per le scadenze simultanee. *)
let settle (s : t) events =
  let s, events =
    match s.running with
    | Some a when a.completes_at <= s.clock ->
        { s with running = None },
        Completed (a.request.id, s.clock) :: events
    | _ -> s, events
  in
  let kept, events =
    List.fold_left
      (fun (kept, events) r ->
        if expires_at r <= s.clock then
          kept, Expired (r.id, s.clock) :: events
        else r :: kept, events)
      ([], events) s.queue
  in
  let s = { s with queue = List.rev kept } in
  match s.running with
  | Some _ -> s, events
  | None ->
      let chosen =
        List.fold_left
          (fun best r ->
            if r.release > s.clock then best
            else
              match best with
              | None -> Some r
              | Some b -> if better r b then Some r else best)
          None s.queue
      in
      match chosen with
      | None -> s, events
      | Some r ->
          (* La scadenza è stata verificata: clock+duration <= deadline,
             quindi questa somma è rappresentabile. *)
          let a =
            { request = r; started_at = s.clock;
              completes_at = Int64.add s.clock r.duration }
          in
          { s with running = Some a;
                   queue = List.filter (fun q -> q.id <> r.id) s.queue },
          Started (r.id, s.clock) :: events

let next_instant (s : t) =
  let include_time best time =
    if time <= s.clock then best
    else
      match best with
      | None -> Some time
      | Some previous -> Some (Int64.min previous time)
  in
  let initial =
    match s.running with
    | None -> None
    | Some a -> include_time None a.completes_at
  in
  List.fold_left
    (fun best r ->
      include_time (include_time best r.release) (expires_at r))
    initial s.queue

let advance_to s target =
  let rec loop s events =
    let s, events = settle s events in
    match next_instant s with
    | Some time when time <= target ->
        loop { s with clock = time } events
    | _ -> { s with clock = target }, events
  in
  loop s []

let step (s : t) command =
  let at = timestamp command in
  let validation =
    if at < 0L then Error (Negative_timestamp at)
    else if at < s.clock then
      Error (Regressive_time { current = s.clock; supplied = at })
    else
      match command with
      | Submit { request; _ } ->
          if Ids.mem request.id s.seen then
            Error (Reused_identifier request.id)
          else validate_request at request
      | Cancel _ | Advance _ -> Ok ()
  in
  match validation with
  | Error error -> Error error
  | Ok () ->
      let s, events = advance_to s at in
      let s, events, cancelled =
        match command with
        | Advance _ -> s, events, None
        | Submit { request; _ } ->
            let s =
              { s with queue = s.queue @ [request];
                       seen = Ids.add request.id s.seen }
            in
            let s, events = settle s events in
            s, events, None
        | Cancel { id; _ } ->
            let found = List.exists (fun r -> r.id = id) s.queue in
            let s, events =
              if found then
                { s with queue = List.filter (fun r -> r.id <> id) s.queue },
                Cancelled (id, at) :: events
              else s, events
            in
            let s, events = settle s events in
            s, events, Some found
      in
      Ok (s, { events = List.rev events; cancelled })

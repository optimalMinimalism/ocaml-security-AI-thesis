type request = {
  id : string;
  priority : int;
  release : int64;
  duration : int64;
  deadline : int64;
}

type command =
  | Submit of int64 * request
  | Cancel of int64 * string
  | Advance of int64

type event =
  | Started of string * int64
  | Completed of string * int64
  | Expired of string * int64
  | Cancelled of string * int64

type error =
  | Invalid_request of string
  | Reused_identifier of string
  | Regressive_time of { current : int64; requested : int64 }

type bus_state = Free | Busy

type snapshot = {
  time : int64;
  bus : bus_state;
  active : request option;
  waiting : request list;
}

module Ids = Set.Make (String)

type active = { request : request; finishes : int64 }

type state = {
  now : int64;
  active_request : active option;
  queue : request list;
  used : Ids.t;
}

type step_output = {
  events : event list;
  cancelled : bool option;
}

let create () = { now = 0L; active_request = None; queue = []; used = Ids.empty }

let snapshot s = {
  time = s.now;
  bus = (match s.active_request with None -> Free | Some _ -> Busy);
  active = Option.map (fun a -> a.request) s.active_request;
  waiting = s.queue;
}

(* The first infeasible instant is max(release, deadline-duration+1).
   Avoid overflowing when deadline-duration is negative or when the
   first infeasible instant would lie beyond Int64.max_int. *)
let expiration r =
  if Int64.compare r.deadline r.duration < 0 then Some r.release
  else
    let latest = Int64.sub r.deadline r.duration in
    if latest = Int64.max_int then None
    else Some (Int64.max r.release (Int64.succ latest))

let compare_request a b =
  let c = Int.compare a.priority b.priority in
  if c <> 0 then c else Int64.compare a.deadline b.deadline

(* Process all events at [s.now], recording events in reverse order. *)
let settle s events =
  let s, events = match s.active_request with
    | Some a when a.finishes = s.now ->
        ({ s with active_request = None }, Completed (a.request.id, s.now) :: events)
    | _ -> (s, events)
  in
  let remaining_rev, events = List.fold_left (fun (kept, events) r ->
    match expiration r with
    | Some t when Int64.compare t s.now <= 0 ->
        (kept, Expired (r.id, s.now) :: events)
    | _ -> (r :: kept, events)
  ) ([], events) s.queue in
  let s = { s with queue = List.rev remaining_rev } in
  match s.active_request with
  | Some _ -> (s, events)
  | None ->
      let best = List.fold_left (fun best r ->
        if Int64.compare r.release s.now > 0 then best
        else match best with
          | None -> Some r
          | Some b when compare_request r b < 0 -> Some r
          | Some _ -> best
      ) None s.queue in
      match best with
      | None -> (s, events)
      | Some r ->
          let queue = List.filter (fun q -> q.id <> r.id) s.queue in
          let finishes = Int64.add s.now r.duration in
          ({ s with queue; active_request = Some { request = r; finishes } },
           Started (r.id, s.now) :: events)

let next_instant s target =
  let next = ref None in
  let consider t =
    if Int64.compare t s.now > 0 && Int64.compare t target <= 0 then
      match !next with
      | None -> next := Some t
      | Some old when Int64.compare t old < 0 -> next := Some t
      | Some _ -> ()
  in
  (match s.active_request with None -> () | Some a -> consider a.finishes);
  List.iter (fun r ->
    consider r.release;
    Option.iter consider (expiration r)
  ) s.queue;
  !next

let advance s target =
  let rec loop s events =
    match next_instant s target with
    | None -> ({ s with now = target }, events)
    | Some t ->
        let s, events = settle { s with now = t } events in
        loop s events
  in
  loop s []

let command_time = function
  | Submit (t, _) | Cancel (t, _) | Advance t -> t

let validate_request t r =
  if Int64.compare r.release 0L < 0 then Error (Invalid_request "negative release")
  else if Int64.compare r.release t < 0 then Error (Invalid_request "release precedes submit")
  else if Int64.compare r.duration 0L <= 0 then Error (Invalid_request "duration must be positive")
  else if Int64.compare r.deadline 0L < 0 then Error (Invalid_request "negative deadline")
  else Ok ()

let step s command =
  let t = command_time command in
  if Int64.compare t s.now < 0 then
    Error (Regressive_time { current = s.now; requested = t })
  else
    let validation = match command with
      | Submit (_, r) ->
          (match validate_request t r with
           | Error _ as e -> e
           | Ok () -> if Ids.mem r.id s.used then Error (Reused_identifier r.id) else Ok ())
      | Cancel _ | Advance _ -> Ok ()
    in
    match validation with
    | Error _ as e -> e
    | Ok () ->
        let s, events = advance s t in
        let s, events, cancelled = match command with
          | Advance _ -> (s, events, None)
          | Submit (_, r) ->
              let s = { s with queue = s.queue @ [r]; used = Ids.add r.id s.used } in
              let s, events = settle s events in
              (s, events, None)
          | Cancel (_, id) ->
              let found = List.exists (fun r -> r.id = id) s.queue in
              let s = if found then { s with queue = List.filter (fun r -> r.id <> id) s.queue } else s in
              let events = if found then Cancelled (id, t) :: events else events in
              let s, events = settle s events in
              (s, events, Some found)
        in
        Ok (s, { events = List.rev events; cancelled })

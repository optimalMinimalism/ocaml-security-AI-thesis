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
  | Reused_id of string
  | Regressive_time of int64

type bus = Free | Busy of request

type view = { now : int64; bus : bus; waiting : request list }
type outcome = { events : event list; cancelled : bool option }

type active = { request : request; finish : int64 }
type t = {
  mutable now : int64;
  mutable active : active option;
  mutable waiting : request list;
  seen : (string, unit) Hashtbl.t;
}

let create () =
  { now = 0L; active = None; waiting = []; seen = Hashtbl.create 32 }

let snapshot s =
  { now = s.now;
    bus = (match s.active with None -> Free | Some a -> Busy a.request);
    waiting = s.waiting }

(* Subtraction is safe because release and deadline are nonnegative and
   duration is positive. None means the threshold lies beyond max_int. *)
let expiry r =
  if Int64.compare r.duration r.deadline > 0 then r.release
  else
    let latest = Int64.sub r.deadline r.duration in
    if latest = Int64.max_int then Int64.max_int
    else Int64.max r.release (Int64.succ latest)

let compare_request a b =
  let c = Int.compare a.priority b.priority in
  if c <> 0 then c else Int64.compare a.deadline b.deadline

let process_at s time events =
  s.now <- time;
  (match s.active with
   | Some a when a.finish = time ->
       s.active <- None;
       events := Completed (a.request.id, time) :: !events
   | _ -> ());
  let kept = ref [] in
  List.iter
    (fun r ->
      if Int64.compare (expiry r) time <= 0 then
        events := Expired (r.id, time) :: !events
      else kept := r :: !kept)
    s.waiting;
  s.waiting <- List.rev !kept;
  match s.active with
  | Some _ -> ()
  | None ->
      let best =
        List.fold_left
          (fun best r ->
            if Int64.compare r.release time > 0 then best
            else match best with
              | None -> Some r
              | Some b when compare_request r b < 0 -> Some r
              | Some _ -> best)
          None s.waiting
      in
      match best with
      | None -> ()
      | Some r ->
          s.waiting <- List.filter (fun x -> x.id <> r.id) s.waiting;
          s.active <- Some { request = r; finish = Int64.add time r.duration };
          events := Started (r.id, time) :: !events

let advance s target events =
  let rec loop () =
    let next = ref None in
    let consider t =
      if Int64.compare t s.now > 0 && Int64.compare t target <= 0 then
        match !next with
        | None -> next := Some t
        | Some old when Int64.compare t old < 0 -> next := Some t
        | Some _ -> ()
    in
    (match s.active with None -> () | Some a -> consider a.finish);
    List.iter (fun r -> consider r.release; consider (expiry r)) s.waiting;
    match !next with
    | None -> s.now <- target
    | Some t -> process_at s t events; loop ()
  in
  loop ()

let step s command =
  let time = match command with Submit (t, _) | Cancel (t, _) | Advance t -> t in
  if Int64.compare time s.now < 0 then Error (Regressive_time time)
  else
    let validation = match command with
      | Submit (_, r) ->
          if Int64.compare r.release 0L < 0 || Int64.compare r.deadline 0L < 0
             || Int64.compare r.duration 0L <= 0 then
            Error (Invalid_request "release and deadline must be nonnegative and duration must be positive")
          else if Int64.compare r.release time < 0 then
            Error (Invalid_request "release precedes submission")
          else if Hashtbl.mem s.seen r.id then Error (Reused_id r.id)
          else Ok ()
      | Cancel _ | Advance _ -> Ok ()
    in
    match validation with
    | Error e -> Error e
    | Ok () ->
        let events = ref [] in
        advance s time events;
        let cancelled = match command with
          | Advance _ -> None
          | Submit (_, r) ->
              Hashtbl.add s.seen r.id ();
              s.waiting <- s.waiting @ [r];
              process_at s time events;
              None
          | Cancel (_, id) ->
              let found = List.exists (fun r -> r.id = id) s.waiting in
              if found then begin
                s.waiting <- List.filter (fun r -> r.id <> id) s.waiting;
                events := Cancelled (id, time) :: !events
              end;
              process_at s time events;
              Some found
        in
        Ok { events = List.rev !events; cancelled }

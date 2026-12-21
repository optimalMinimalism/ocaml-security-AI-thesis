type sample = { timestamp_us : int64; value : float }
type event = Sample of sample | Trigger | Rearm
type recording = { before : sample list; after : sample list }
type state = Waiting | Collecting | Complete of recording

type phase =
  | Waiting_phase
  | Collecting_phase of sample list * sample list * int
  | Complete_phase of recording

type t = {
  n : int;
  m : int;
  pending : sample Queue.t;
  mutable phase : phase;
}

let create ~n ~m =
  if n <= 0 || m <= 0 then invalid_arg "Event_recorder.create: n and m must be positive";
  { n; m; pending = Queue.create (); phase = Waiting_phase }

let snapshot t =
  match t.phase with
  | Waiting_phase -> Waiting
  | Collecting_phase _ -> Collecting
  | Complete_phase recording -> Complete recording

let finite x =
  match classify_float x with
  | FP_normal | FP_subnormal | FP_zero -> true
  | FP_infinite | FP_nan -> false

let handle t event =
  (match event with
   | Rearm ->
       Queue.clear t.pending;
       t.phase <- Waiting_phase
   | Trigger ->
       (match t.phase with
        | Waiting_phase ->
            let before = Queue.fold (fun acc sample -> sample :: acc) [] t.pending |> List.rev in
            Queue.clear t.pending;
            t.phase <- Collecting_phase (before, [], 0)
        | Collecting_phase _ | Complete_phase _ -> ())
   | Sample sample ->
       if not (finite sample.value) then
         invalid_arg "Event_recorder.handle: sample value must be finite";
       (match t.phase with
        | Waiting_phase ->
            if Queue.length t.pending = t.n then ignore (Queue.take t.pending);
            Queue.add sample t.pending
        | Collecting_phase (before, after_rev, count) ->
            let after_rev = sample :: after_rev in
            let count = count + 1 in
            if count = t.m then
              t.phase <- Complete_phase { before; after = List.rev after_rev }
            else
              t.phase <- Collecting_phase (before, after_rev, count)
        | Complete_phase _ -> ()));
  snapshot t

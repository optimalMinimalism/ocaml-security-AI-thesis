type sample = { timestamp_us : int64; value : float }
type event = Sample of sample | Trigger | Rearm
type recording = { before : sample list; after : sample list }
type state = Waiting | Collecting | Complete of recording

type phase = Awaiting | Gathering | Done of recording

type t = {
  n : int;
  m : int;
  history : sample Queue.t;
  mutable phase : phase;
  mutable before : sample list;
  mutable after_rev : sample list;
  mutable after_count : int;
}

let create ~n ~m =
  if n <= 0 || m <= 0 then invalid_arg "Event_recorder.create: n and m must be positive";
  { n; m; history = Queue.create (); phase = Awaiting;
    before = []; after_rev = []; after_count = 0 }

let snapshot t =
  match t.phase with
  | Awaiting -> Waiting
  | Gathering -> Collecting
  | Done recording -> Complete recording

let reset t =
  Queue.clear t.history;
  t.before <- [];
  t.after_rev <- [];
  t.after_count <- 0;
  t.phase <- Awaiting

let handle t event =
  (match event with
   | Rearm -> reset t
   | Trigger ->
       (match t.phase with
        | Awaiting ->
            t.before <- List.of_seq (Queue.to_seq t.history);
            Queue.clear t.history;
            t.phase <- Gathering
        | Gathering | Done _ -> ())
   | Sample sample ->
       (match classify_float sample.value with
        | FP_nan | FP_infinite -> invalid_arg "Event_recorder.handle: non-finite sample"
        | FP_normal | FP_subnormal | FP_zero -> ());
       (match t.phase with
        | Awaiting ->
            if Queue.length t.history = t.n then ignore (Queue.take t.history);
            Queue.add sample t.history
        | Gathering ->
            t.after_rev <- sample :: t.after_rev;
            t.after_count <- t.after_count + 1;
            if t.after_count = t.m then begin
              let recording = { before = t.before; after = List.rev t.after_rev } in
              t.before <- [];
              t.after_rev <- [];
              t.phase <- Done recording
            end
        | Done _ -> ()));
  snapshot t

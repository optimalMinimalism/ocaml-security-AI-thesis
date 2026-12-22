type sample = {
  timestamp_us : int64;
  value : float;
}

type event =
  | Sample of sample
  | Trigger
  | Rearm

type recording = {
  before : sample list;
  after : sample list;
}

type state =
  | Waiting
  | Collecting
  | Complete of recording

type phase = Awaiting | Acquiring | Finished

type t = {
  n : int;
  m : int;
  before_samples : sample Queue.t;
  after_samples : sample Queue.t;
  mutable phase : phase;
}

let create ~n ~m =
  if n <= 0 || m <= 0 then
    invalid_arg "Event_recorder.create: n e m devono essere positivi";
  {
    n;
    m;
    before_samples = Queue.create ();
    after_samples = Queue.create ();
    phase = Awaiting;
  }

let snapshot t =
  match t.phase with
  | Awaiting -> Waiting
  | Acquiring -> Collecting
  | Finished ->
      Complete {
        before = List.of_seq (Queue.to_seq t.before_samples);
        after = List.of_seq (Queue.to_seq t.after_samples);
      }

let validate_sample sample =
  match classify_float sample.value with
  | FP_nan | FP_infinite ->
      invalid_arg "Event_recorder.handle: valore del campione non finito"
  | FP_normal | FP_subnormal | FP_zero -> ()

let handle t event =
  (match event with
   | Rearm ->
       Queue.clear t.before_samples;
       Queue.clear t.after_samples;
       t.phase <- Awaiting
   | Trigger ->
       (match t.phase with
        | Awaiting -> t.phase <- Acquiring
        | Acquiring | Finished -> ())
   | Sample sample ->
       (match t.phase with
        | Finished -> ()
        | Awaiting ->
            validate_sample sample;
            (* Rimuove prima di inserire: mai più di n campioni precedenti. *)
            if Queue.length t.before_samples = t.n then
              ignore (Queue.take t.before_samples);
            Queue.add sample t.before_samples
        | Acquiring ->
            validate_sample sample;
            Queue.add sample t.after_samples;
            if Queue.length t.after_samples = t.m then
              t.phase <- Finished));
  snapshot t

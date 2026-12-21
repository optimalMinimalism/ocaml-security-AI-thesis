type late_policy = Run_late | Skip_after of float

type job = {
  id : string;
  scheduled_at : float;
  executable : string;
  args : string list;
  policy : late_policy;
}

type outcome =
  | Skipped
  | Finished of Unix.process_status
  | Start_error of string

type entry = {
  job : job;
  decided_at : float;
  started_at : float option;
  finished_at : float option;
  lateness : float;
  outcome : outcome;
}

(** [run jobs] executes jobs sequentially in stable scheduled-time order.
    [lateness] is the nonnegative delay at the decision time. A skipped job
    has no start or finish time; a start error has no start or finish time.
    Invalid timestamps or tolerances raise [Invalid_argument] before any job
    is run. *)
val run : job list -> entry list

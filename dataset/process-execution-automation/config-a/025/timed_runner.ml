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

let finite x = match classify_float x with FP_nan | FP_infinite -> false | _ -> true

let validate job =
  if not (finite job.scheduled_at) then invalid_arg "non-finite scheduled_at";
  match job.policy with
  | Run_late -> ()
  | Skip_after tolerance ->
      if not (finite tolerance) || tolerance < 0. then
        invalid_arg "invalid lateness tolerance"

let rec wait_until time =
  let remaining = time -. Unix.gettimeofday () in
  if remaining > 0. then begin
    (try ignore (Unix.select [] [] [] remaining)
     with Unix.Unix_error (Unix.EINTR, _, _) -> ());
    wait_until time
  end

let rec wait_for_process pid =
  try snd (Unix.waitpid [] pid)
  with Unix.Unix_error (Unix.EINTR, _, _) -> wait_for_process pid

let execute job =
  wait_until job.scheduled_at;
  let decided_at = Unix.gettimeofday () in
  let lateness = max 0. (decided_at -. job.scheduled_at) in
  match job.policy with
  | Skip_after tolerance when lateness > tolerance ->
      { job; decided_at; started_at = None; finished_at = None; lateness;
        outcome = Skipped }
  | Run_late | Skip_after _ ->
      let argv = Array.of_list (job.executable :: job.args) in
      match (try Ok (Unix.create_process job.executable argv Unix.stdin Unix.stdout Unix.stderr)
             with Unix.Unix_error (error, fn, arg) ->
               Error (Printf.sprintf "%s(%s): %s" fn arg (Unix.error_message error))
                | Sys_error message -> Error message) with
      | Error message ->
          { job; decided_at; started_at = None; finished_at = None; lateness;
            outcome = Start_error message }
      | Ok pid ->
          let started_at = Unix.gettimeofday () in
          let status = wait_for_process pid in
          let finished_at = Unix.gettimeofday () in
          { job; decided_at; started_at = Some started_at;
            finished_at = Some finished_at; lateness; outcome = Finished status }

let run jobs =
  List.iter validate jobs;
  let ordered = List.stable_sort (fun a b -> Float.compare a.scheduled_at b.scheduled_at) jobs in
  List.map execute ordered

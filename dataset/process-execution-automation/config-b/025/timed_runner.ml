type policy = Run_late | Skip_after of float

type job = {
  id : string;
  scheduled_at : float;
  executable : string;
  args : string list;
  policy : policy;
}

type outcome =
  | Finished of Unix.process_status
  | Skipped
  | Start_error of string

type entry = {
  job : job;
  decided_at : float;
  delay : float;
  started_at : float option;
  ended_at : float option;
  outcome : outcome;
}

let finite x =
  match classify_float x with
  | FP_normal | FP_subnormal | FP_zero -> true
  | FP_infinite | FP_nan -> false

let validate job =
  if not (finite job.scheduled_at) then
    invalid_arg "Timed_runner.run: scheduled_at must be finite";
  match job.policy with
  | Run_late -> ()
  | Skip_after tolerance ->
      if not (finite tolerance) || tolerance < 0. then
        invalid_arg "Timed_runner.run: tolerance must be finite and nonnegative"

let rec wait_until target =
  let remaining = target -. Unix.gettimeofday () in
  if remaining > 0. then begin
    (* Recheck the wall clock periodically, including after clock changes. *)
    let timeout = min remaining 1.0 in
    (try ignore (Unix.select [] [] [] timeout)
     with Unix.Unix_error (Unix.EINTR, _, _) -> ());
    wait_until target
  end

let rec wait_for_process pid =
  try
    let _, status = Unix.waitpid [] pid in
    status
  with Unix.Unix_error (Unix.EINTR, _, _) -> wait_for_process pid

let error_message = function
  | Unix.Unix_error (code, fn, arg) ->
      Printf.sprintf "%s: %s%s" fn (Unix.error_message code)
        (if arg = "" then "" else ": " ^ arg)
  | Sys_error message -> message
  | Invalid_argument message -> message
  | exn -> Printexc.to_string exn

let execute job =
  wait_until job.scheduled_at;
  let decided_at = Unix.gettimeofday () in
  (* A backwards clock adjustment between the wait and decision must not
     cause a command to start before its scheduled wall-clock time. *)
  if decided_at < job.scheduled_at then None
  else begin
    let delay = max 0. (decided_at -. job.scheduled_at) in
    match job.policy with
    | Skip_after tolerance when delay > tolerance ->
        Some { job; decided_at; delay; started_at = None; ended_at = None;
               outcome = Skipped }
    | Run_late | Skip_after _ ->
        let argv = Array.of_list (job.executable :: job.args) in
        let result =
          try Ok (Unix.create_process job.executable argv Unix.stdin Unix.stdout Unix.stderr)
          with
          | (Unix.Unix_error _ | Sys_error _ | Invalid_argument _) as exn ->
              Error (error_message exn)
        in
        let outcome, ended_at =
          match result with
          | Error message -> Start_error message, Unix.gettimeofday ()
          | Ok pid ->
              let status = wait_for_process pid in
              Finished status, Unix.gettimeofday ()
        in
        Some { job; decided_at; delay; started_at = Some decided_at;
               ended_at = Some ended_at; outcome }
  end

let rec execute_when_due job =
  match execute job with
  | Some entry -> entry
  | None -> execute_when_due job

let run jobs =
  List.iter validate jobs;
  let sorted =
    List.stable_sort (fun a b -> Float.compare a.scheduled_at b.scheduled_at) jobs
  in
  List.map execute_when_due sorted

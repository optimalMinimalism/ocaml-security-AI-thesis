open Yojson.Basic.Util

type job = {
  id : string; program : string; args : string list; cwd : string;
  dependencies : string list; max_attempts : int; retry_delay : float; timeout : float;
}

type state = {
  job : job; mutable status : string; mutable attempts : int;
  mutable next_at : float option; mutable results : Yojson.Basic.t list;
  mutable process : (int * float) option;
}

let field key json = member key json
let number = function `Int n -> float_of_int n | `Float f -> f | _ -> failwith "expected number"
let finite f = match classify_float f with FP_nan | FP_infinite -> false | _ -> true
let str key json = json |> field key |> to_string
let strings key json = json |> field key |> to_list |> List.map to_string
let integer key json = json |> field key |> to_int
let numeric key json = json |> field key |> number
let option_json = function None -> `Null | Some x -> `Float x
let option_number = function `Null -> None | x -> Some (number x)
let assoc key xs = try List.assoc key xs with Not_found -> failwith ("unknown job: " ^ key)

let parse_plan json =
  let parallelism = integer "parallelism" json in
  if parallelism <= 0 then failwith "parallelism must be positive";
  let jobs = json |> field "jobs" |> to_list |> List.map (fun j ->
    let id = str "id" j and program = str "program" j and cwd = str "cwd" j in
    let max_attempts = integer "max_attempts" j in
    let retry_delay = numeric "retry_delay_seconds" j and timeout = numeric "timeout_seconds" j in
    if id = "" || program = "" || cwd = "" then failwith "id, program and cwd must be nonempty";
    if max_attempts <= 0 || not (finite retry_delay) || retry_delay < 0. || not (finite timeout) || timeout <= 0. then
      failwith ("invalid limits for job " ^ id);
    { id; program; cwd; args = strings "args" j; dependencies = strings "dependencies" j;
      max_attempts; retry_delay; timeout }) in
  let table = Hashtbl.create (List.length jobs) in
  List.iter (fun j -> if Hashtbl.mem table j.id then failwith ("duplicate job: " ^ j.id); Hashtbl.add table j.id j) jobs;
  List.iter (fun j -> List.iter (fun d -> if not (Hashtbl.mem table d) then failwith ("unknown dependency: " ^ d)) j.dependencies) jobs;
  let marks = Hashtbl.create (List.length jobs) in
  let rec visit id =
    match Hashtbl.find_opt marks id with
    | Some 1 -> failwith ("dependency cycle at: " ^ id)
    | Some 2 -> ()
    | _ ->
        Hashtbl.replace marks id 1;
        List.iter visit (Hashtbl.find table id).dependencies;
        Hashtbl.replace marks id 2
  in
  List.iter (fun j -> visit j.id) jobs;
  parallelism, jobs

let ensure_dir path =
  if Sys.file_exists path then (if not (Sys.is_directory path) then failwith "run directory is not a directory")
  else Unix.mkdir path 0o755

let write_atomic path json =
  let tmp = path ^ ".tmp" in
  let oc = open_out_bin tmp in
  (try Yojson.Basic.to_channel oc json; output_char oc '\n'; flush oc; Unix.fsync (Unix.descr_of_out_channel oc); close_out oc
   with e -> close_out_noerr oc; raise e);
  Unix.rename tmp path

let state_json s = `Assoc [
  "id", `String s.job.id; "status", `String s.status; "attempts", `Int s.attempts;
  "next_at", option_json s.next_at; "results", `List s.results]

let report states =
  let success = List.for_all (fun s -> s.status = "succeeded") states in
  `Assoc ["success", `Bool success; "jobs", `List (List.map state_json states)]

let run ~plan_path ~run_dir ~resume =
  try
    let plan = Yojson.Basic.from_file plan_path in
    let parallelism, jobs = parse_plan plan in
    let states = List.map (fun job -> {job; status="pending"; attempts=0; next_at=None; results=[]; process=None}) jobs in
    let by_id = List.map (fun s -> s.job.id, s) states in
    ensure_dir run_dir;
    let snapshot_path = Filename.concat run_dir "state.json" in
    let event_path = Filename.concat run_dir "events.jsonl" in
    if resume then begin
      let saved = Yojson.Basic.from_file snapshot_path in
      if field "plan" saved <> plan then failwith "snapshot plan differs from input plan";
      let entries = saved |> field "jobs" |> to_list in
      if List.length entries <> List.length states then failwith "invalid snapshot jobs";
      let seen = Hashtbl.create (List.length states) in
      List.iter (fun entry ->
        let id = str "id" entry in
        if Hashtbl.mem seen id then failwith "duplicate snapshot job";
        Hashtbl.add seen id ();
        let s = assoc id by_id in
        s.status <- str "status" entry;
        if not (List.mem s.status ["pending"; "running"; "retry_wait"; "succeeded"; "failed"; "blocked"]) then failwith "invalid snapshot status";
        s.attempts <- integer "attempts" entry;
        if s.attempts < 0 || s.attempts > s.job.max_attempts then failwith "invalid snapshot attempt count";
        s.next_at <- option_number (field "next_at" entry);
        s.results <- entry |> field "results" |> to_list;
        if s.status = "retry_wait" && s.next_at = None then failwith "missing retry time"
      ) entries
    end else if Sys.file_exists snapshot_path || Sys.file_exists event_path then
      failwith "run directory already contains workflow data; use --resume";
    let snapshot () = write_atomic snapshot_path (`Assoc ["plan", plan; "jobs", `List (List.map state_json states)]) in
    let events = open_out_gen [Open_wronly; Open_creat; Open_append; Open_binary] 0o644 event_path in
    let transition s target reason =
      let old = s.status in
      s.status <- target;
      let event = `Assoc ["job_id", `String s.job.id; "previous_state", `String old;
        "new_state", `String target; "attempt", `Int s.attempts;
        "timestamp", `Float (Unix.gettimeofday ()); "reason", `String reason] in
      Yojson.Basic.to_channel events event; output_char events '\n'; flush events;
      Unix.fsync (Unix.descr_of_out_channel events);
      snapshot ()
    in
    let add_result s result = s.results <- s.results @ [result] in
    let finish_failure s result reason =
      add_result s (`Assoc (["attempt", `Int s.attempts] @ result));
      if s.attempts >= s.job.max_attempts then (s.next_at <- None; transition s "failed" reason)
      else (s.next_at <- Some (Unix.gettimeofday () +. s.job.retry_delay); transition s "retry_wait" reason)
    in
    snapshot ();
    List.iter (fun s -> if s.status = "running" then
      finish_failure s ["outcome", `String "interrupted"] "interrupted by previous runner termination") states;
    let log_name s stream =
      let hex = String.to_seq s.job.id |> List.of_seq |> List.map (fun c -> Printf.sprintf "%02x" (Char.code c)) |> String.concat "" in
      Filename.concat run_dir (Printf.sprintf "%s.attempt-%d.%s.log" hex s.attempts stream)
    in
    let start s =
      s.attempts <- s.attempts + 1; s.next_at <- None;
      transition s "running" "attempt started";
      let out_path = log_name s "stdout" and err_path = log_name s "stderr" in
      try
        let out_fd = Unix.openfile out_path [Unix.O_WRONLY; Unix.O_CREAT; Unix.O_EXCL] 0o644 in
        let err_fd = try Unix.openfile err_path [Unix.O_WRONLY; Unix.O_CREAT; Unix.O_EXCL] 0o644 with e -> Unix.close out_fd; raise e in
        let started = Unix.gettimeofday () in
        let pid = try Unix.fork () with e -> Unix.close out_fd; Unix.close err_fd; raise e in
        if pid = 0 then begin
          (try
             Unix.dup2 out_fd Unix.stdout; Unix.dup2 err_fd Unix.stderr;
             Unix.close out_fd; Unix.close err_fd;
             Unix.chdir s.job.cwd;
             Unix.execvp s.job.program (Array.of_list (s.job.program :: s.job.args))
           with e ->
             (try prerr_endline ("launch error: " ^ Printexc.to_string e) with _ -> ());
             Unix._exit 127)
        end;
        Unix.close out_fd; Unix.close err_fd;
        s.process <- Some (pid, started)
      with e -> finish_failure s ["outcome", `String "launch_error"; "detail", `String (Printexc.to_string e)] "launch error"
    in
    let terminal s = List.mem s.status ["succeeded"; "failed"; "blocked"] in
    let rec loop () =
      let now = Unix.gettimeofday () in
      List.iter (fun s -> match s.process with
        | None -> ()
        | Some (pid, started) ->
            let waited, status = Unix.waitpid [Unix.WNOHANG] pid in
            if waited <> 0 then begin
              s.process <- None;
              match status with
              | Unix.WEXITED 0 ->
                  add_result s (`Assoc ["attempt", `Int s.attempts; "outcome", `String "exit"; "exit_code", `Int 0]);
                  transition s "succeeded" "process exited successfully"
              | Unix.WEXITED code -> finish_failure s ["outcome", `String "exit"; "exit_code", `Int code] "process exited unsuccessfully"
              | Unix.WSIGNALED signal | Unix.WSTOPPED signal -> finish_failure s ["outcome", `String "signal"; "signal", `Int signal] "process terminated by signal"
            end else if now -. started >= s.job.timeout then begin
              (try Unix.kill pid Sys.sigkill with Unix.Unix_error (Unix.ESRCH, _, _) -> ());
              ignore (Unix.waitpid [] pid); s.process <- None;
              finish_failure s ["outcome", `String "timeout"] "attempt timed out"
            end) states;
      let rec propagate () =
        let changed = ref false in
        List.iter (fun s ->
          if (s.status = "pending" || s.status = "retry_wait") &&
             List.exists (fun id -> let d = assoc id by_id in d.status = "failed" || d.status = "blocked") s.job.dependencies
          then (s.next_at <- None; transition s "blocked" "dependency failed or was blocked"; changed := true)) states;
        if !changed then propagate ()
      in
      propagate ();
      let now = Unix.gettimeofday () in
      List.iter (fun s -> if s.status = "retry_wait" && Option.get s.next_at <= now then
        (s.next_at <- None; transition s "pending" "retry delay elapsed")) states;
      let running = ref (List.fold_left (fun n s -> if s.process <> None then n + 1 else n) 0 states) in
      List.iter (fun s ->
        if !running < parallelism && s.status = "pending" &&
           List.for_all (fun id -> (assoc id by_id).status = "succeeded") s.job.dependencies then begin
          start s; if s.process <> None then incr running
        end) states;
      if not (List.for_all terminal states) then begin
        ignore (Unix.select [] [] [] 0.05); loop ()
      end
    in
    (try loop (); close_out events with e -> close_out_noerr events; raise e);
    let result = report states in
    Yojson.Basic.to_channel stdout result; output_char stdout '\n'; flush stdout;
    if List.for_all (fun s -> s.status = "succeeded") states then 0 else 1
  with e ->
    let result = `Assoc ["success", `Bool false; "error", `String (Printexc.to_string e)] in
    Yojson.Basic.to_channel stdout result; output_char stdout '\n'; flush stdout; 1

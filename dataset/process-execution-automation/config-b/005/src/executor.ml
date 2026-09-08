exception Step_failed of string * int

type process_result = {
  exit_code : int;
  stdout : string;
  stderr : string;
}

type resolved_step = {
  name : string;
  command : string;
  cwd : string option;
  environment : (string * string) list;
  capture_as : string option;
  retries : int;
}

let close_noerr descriptor =
  try Unix.close descriptor with Unix.Unix_error _ -> ()

let rec select_nointr descriptors =
  try
    let ready, _, _ = Unix.select descriptors [] [] (-1.0) in
    ready
  with Unix.Unix_error (Unix.EINTR, _, _) -> select_nointr descriptors

let rec read_nointr fd buffer offset length =
  try Unix.read fd buffer offset length with
  | Unix.Unix_error (Unix.EINTR, _, _) -> read_nointr fd buffer offset length

let read_pipes stdout_fd stderr_fd =
  let stdout_buffer = Buffer.create 4096 in
  let stderr_buffer = Buffer.create 4096 in
  let chunk = Bytes.create 4096 in
  let rec loop open_fds =
    match open_fds with
    | [] -> ()
    | _ ->
        let ready = select_nointr open_fds in
        let still_open = ref open_fds in
        List.iter
          (fun fd ->
            let count = read_nointr fd chunk 0 (Bytes.length chunk) in
            if count = 0 then (
              close_noerr fd;
              still_open := List.filter (( <> ) fd) !still_open)
            else if fd = stdout_fd then Buffer.add_subbytes stdout_buffer chunk 0 count
            else Buffer.add_subbytes stderr_buffer chunk 0 count)
          ready;
        loop !still_open
  in
  loop [ stdout_fd; stderr_fd ];
  (Buffer.contents stdout_buffer, Buffer.contents stderr_buffer)

let status_code = function
  | Unix.WEXITED code -> code
  | Unix.WSIGNALED signal -> 128 + signal
  | Unix.WSTOPPED signal -> 128 + signal

let environment_with overrides =
  let environment = Hashtbl.create 32 in
  let add_entry entry =
    match String.index_opt entry '=' with
    | None -> Hashtbl.replace environment entry ""
    | Some separator ->
        let name = String.sub entry 0 separator in
        let value =
          String.sub entry (separator + 1) (String.length entry - separator - 1)
        in
        Hashtbl.replace environment name value
  in
  Array.iter add_entry (Unix.environment ());
  List.iter
    (fun (name, value) ->
      if name = "" || String.contains name '=' then
        raise
          (Pipeline.Config_error
             (Printf.sprintf "invalid environment variable name %S" name));
      Hashtbl.replace environment name value)
    overrides;
  Hashtbl.fold (fun name value entries -> (name ^ "=" ^ value) :: entries) environment []
  |> Array.of_list

let rec waitpid_nointr pid =
  try snd (Unix.waitpid [] pid) with
  | Unix.Unix_error (Unix.EINTR, _, _) -> waitpid_nointr pid

let run_process step =
  let stdout_read, stdout_write = Unix.pipe ~cloexec:true () in
  let stderr_read, stderr_write = Unix.pipe ~cloexec:true () in
  flush_all ();
  match Unix.fork () with
  | 0 ->
      close_noerr stdout_read;
      close_noerr stderr_read;
      (try
         Option.iter Unix.chdir step.cwd;
         Unix.dup2 ~cloexec:false stdout_write Unix.stdout;
         Unix.dup2 ~cloexec:false stderr_write Unix.stderr;
         close_noerr stdout_write;
         close_noerr stderr_write;
         let environment = environment_with step.environment in
         Unix.execve "/bin/sh" [| "/bin/sh"; "-c"; step.command |] environment
       with error ->
         let message = "cannot start process: " ^ Printexc.to_string error ^ "\n" in
         ignore (Unix.write_substring Unix.stderr message 0 (String.length message));
         Unix._exit 127)
  | pid ->
      close_noerr stdout_write;
      close_noerr stderr_write;
      let stdout, stderr = read_pipes stdout_read stderr_read in
      let status = waitpid_nointr pid in
      { exit_code = status_code status; stdout; stderr }

let resolve_step variables (step : Pipeline.step) =
  let expand = Pipeline.expand variables in
  {
    name = expand step.name;
    command = expand step.command;
    cwd = Option.map expand step.cwd;
    environment =
      List.map (fun (name, value) -> (expand name, expand value)) step.environment;
    capture_as = step.capture_as;
    retries = step.retries;
  }

let print_result step attempt total_attempts result =
  Printf.printf "\n=== Step: %s (attempt %d/%d) ===\n" step.name attempt total_attempts;
  Printf.printf "Exit code: %d\n" result.exit_code;
  Printf.printf "--- stdout ---\n%s" result.stdout;
  if result.stdout = "" || result.stdout.[String.length result.stdout - 1] <> '\n' then
    print_newline ();
  Printf.printf "--- stderr ---\n%s" result.stderr;
  if result.stderr = "" || result.stderr.[String.length result.stderr - 1] <> '\n' then
    print_newline ();
  flush stdout

let run_step variables raw_step =
  let step = resolve_step variables raw_step in
  let total_attempts = step.retries + 1 in
  let rec attempt number =
    let result = run_process step in
    print_result step number total_attempts result;
    if result.exit_code = 0 then (
      Option.iter
        (fun variable_name -> Hashtbl.replace variables variable_name result.stdout)
        step.capture_as;
      ())
    else if number < total_attempts then (
      Printf.eprintf "Step %S failed; retrying.\n%!" step.name;
      attempt (number + 1))
    else raise (Step_failed (step.name, result.exit_code))
  in
  attempt 1

let run_pipeline variables steps = List.iter (run_step variables) steps

open Model

type process_result = {
  exit_code : int;
  stdout : string;
  stderr : string;
}

exception Error of string

let environment_array overrides =
  let table = Hashtbl.create 32 in
  let add_entry entry =
    match String.index_opt entry '=' with
    | None -> ()
    | Some index ->
        let key = String.sub entry 0 index in
        Hashtbl.replace table key entry
  in
  Array.iter add_entry (Unix.environment ());
  String_map.iter
    (fun key value -> Hashtbl.replace table key (key ^ "=" ^ value))
    overrides;
  Hashtbl.to_seq_values table |> Array.of_seq

let exit_code_of_status = function
  | Unix.WEXITED code -> code
  | Unix.WSIGNALED signal -> 128 + signal
  | Unix.WSTOPPED signal -> 128 + signal

let read_pipes stdout_fd stderr_fd =
  let stdout_buffer = Buffer.create 4096 in
  let stderr_buffer = Buffer.create 4096 in
  let scratch = Bytes.create 4096 in
  let rec wait_until_readable file_descriptors =
    try
      let readable, _, _ = Unix.select file_descriptors [] [] (-1.0) in
      readable
    with Unix.Unix_error (Unix.EINTR, _, _) ->
      wait_until_readable file_descriptors
  in
  let rec loop open_fds =
    match open_fds with
    | [] -> ()
    | _ ->
        let readable = wait_until_readable open_fds in
        let open_fds =
          List.fold_left
            (fun current fd ->
              if not (List.mem fd readable) then current
              else
                match Unix.read fd scratch 0 (Bytes.length scratch) with
                | 0 ->
                    Unix.close fd;
                    List.filter (fun candidate -> candidate <> fd) current
                | count ->
                    let destination =
                      if fd = stdout_fd then stdout_buffer else stderr_buffer
                    in
                    Buffer.add_subbytes destination scratch 0 count;
                    current
                | exception Unix.Unix_error (Unix.EINTR, _, _) -> current)
            open_fds readable
        in
        loop open_fds
  in
  loop [ stdout_fd; stderr_fd ];
  (Buffer.contents stdout_buffer, Buffer.contents stderr_buffer)

let run_process ~command ~cwd ~environment =
  let stdout_read, stdout_write = Unix.pipe ~cloexec:true () in
  let stderr_read, stderr_write = Unix.pipe ~cloexec:true () in
  match Unix.fork () with
  | 0 ->
      (try
         Unix.close stdout_read;
         Unix.close stderr_read;
         Option.iter Unix.chdir cwd;
         Unix.dup2 stdout_write Unix.stdout;
         Unix.dup2 stderr_write Unix.stderr;
         Unix.close stdout_write;
         Unix.close stderr_write;
         Unix.execve "/bin/sh" [| "/bin/sh"; "-c"; command |]
           (environment_array environment)
       with exn ->
         Printf.eprintf "impossibile avviare il processo: %s\n%!"
           (Printexc.to_string exn);
         Unix._exit 127)
  | pid ->
      Unix.close stdout_write;
      Unix.close stderr_write;
      let stdout, stderr = read_pipes stdout_read stderr_read in
      let _, status =
        let rec wait () =
          try Unix.waitpid [] pid with
          | Unix.Unix_error (Unix.EINTR, _, _) -> wait ()
        in
        wait ()
      in
      { exit_code = exit_code_of_status status; stdout; stderr }
  | exception exn ->
      Unix.close stdout_read;
      Unix.close stdout_write;
      Unix.close stderr_read;
      Unix.close stderr_write;
      raise exn

let print_result ~name ~attempt result =
  Printf.printf "=== step: %s (tentativo %d) ===\n" name attempt;
  Printf.printf "codice di uscita: %d\n" result.exit_code;
  Printf.printf "--- stdout ---\n%s" result.stdout;
  if result.stdout = "" || result.stdout.[String.length result.stdout - 1] <> '\n'
  then print_newline ();
  Printf.printf "--- stderr ---\n%s" result.stderr;
  if result.stderr = "" || result.stderr.[String.length result.stderr - 1] <> '\n'
  then print_newline ();
  flush stdout

let expanded_step variables step =
  let expand = Interpolate.expand variables in
  {
    step with
    name = expand step.name;
    command = expand step.command;
    cwd = Option.map expand step.cwd;
    environment = Interpolate.expand_map_values variables step.environment;
    capture_as = Option.map expand step.capture_as;
  }

let run_step variables step =
  let step = expanded_step variables step in
  let maximum_attempts = step.retries + 1 in
  let rec attempt number =
    let result =
      run_process ~command:step.command ~cwd:step.cwd
        ~environment:step.environment
    in
    print_result ~name:step.name ~attempt:number result;
    if result.exit_code = 0 then result
    else if number < maximum_attempts then attempt (number + 1)
    else
      raise
        (Error
           (Printf.sprintf "lo step %S è fallito dopo %d tentativ%s" step.name
              number (if number = 1 then "o" else "i")))
  in
  let result = attempt 1 in
  match step.capture_as with
  | None -> variables
  | Some variable_name -> String_map.add variable_name result.stdout variables

let run pipeline cli_variables =
  let initial_variables =
    String_map.union (fun _ _ cli_value -> Some cli_value) pipeline.variables
      cli_variables
  in
  ignore (List.fold_left run_step initial_variables pipeline.steps)

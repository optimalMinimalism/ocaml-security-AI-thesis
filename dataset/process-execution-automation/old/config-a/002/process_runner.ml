open Types

let command_line task =
  String.concat " " (task.command :: task.arguments)

let replace_env_var env assignment =
  let name =
    match String.index_opt assignment '=' with
    | Some index -> String.sub assignment 0 index
    | None -> assignment
  in
  let prefix = name ^ "=" in
  let without_name =
    Array.to_list env
    |> List.filter (fun item -> not (String.starts_with ~prefix item))
  in
  Array.of_list (assignment :: without_name)

let environment_for task =
  List.fold_left
    (fun env (item : environment_variable) ->
      replace_env_var env (item.name ^ "=" ^ item.value))
    (Unix.environment ()) task.environment

let close_quietly fd =
  try Unix.close fd with Unix.Unix_error (_, _, _) -> ()

let read_available fd buffer =
  let chunk = Bytes.create 4096 in
  try
    match Unix.read fd chunk 0 (Bytes.length chunk) with
    | 0 -> `Closed
    | count ->
        Buffer.add_subbytes buffer chunk 0 count;
        `Open
  with
  | Unix.Unix_error ((Unix.EAGAIN | Unix.EWOULDBLOCK), _, _) -> `Open
  | Unix.Unix_error (Unix.EINTR, _, _) -> `Open

let rec remove_fd fd = function
  | [] -> []
  | x :: xs when x = fd -> xs
  | x :: xs -> x :: remove_fd fd xs

let capture_pipes stdout_fd stderr_fd =
  Unix.set_nonblock stdout_fd;
  Unix.set_nonblock stderr_fd;
  let stdout_buffer = Buffer.create 4096 in
  let stderr_buffer = Buffer.create 4096 in
  let rec loop active =
    match active with
    | [] -> ()
    | _ ->
        let readable, _, _ = Unix.select active [] [] 0.1 in
        let active =
          List.fold_left
            (fun current fd ->
              let buffer = if fd = stdout_fd then stdout_buffer else stderr_buffer in
              match read_available fd buffer with
              | `Open -> current
              | `Closed ->
                  close_quietly fd;
                  remove_fd fd current)
            active readable
        in
        loop active
  in
  loop [ stdout_fd; stderr_fd ];
  (Buffer.contents stdout_buffer, Buffer.contents stderr_buffer)

let exit_code_of_status = function
  | Unix.WEXITED code -> code
  | Unix.WSIGNALED signal -> 128 + signal
  | Unix.WSTOPPED signal -> 128 + signal

let run_task task =
  let stdout_read, stdout_write = Unix.pipe () in
  let stderr_read, stderr_write = Unix.pipe () in
  match Unix.fork () with
  | 0 ->
      close_quietly stdout_read;
      close_quietly stderr_read;
      Unix.dup2 stdout_write Unix.stdout;
      Unix.dup2 stderr_write Unix.stderr;
      close_quietly stdout_write;
      close_quietly stderr_write;
      (match task.working_directory with
      | Some directory -> Unix.chdir directory
      | None -> ());
      let argv = Array.of_list (task.command :: task.arguments) in
      let env = environment_for task in
      (try Unix.execvpe task.command argv env
       with exn ->
         Printf.eprintf "Impossibile avviare il comando '%s': %s\n%!" task.command
           (Printexc.to_string exn);
         exit 127)
  | pid ->
      close_quietly stdout_write;
      close_quietly stderr_write;
      let stdout, stderr = capture_pipes stdout_read stderr_read in
      let _, status = Unix.waitpid [] pid in
      { task; stdout; stderr; exit_code = exit_code_of_status status }

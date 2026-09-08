open Types

exception Process_error of string

let split_environment_entry entry =
  match String.index_opt entry '=' with
  | None -> (entry, "")
  | Some index ->
      let name = String.sub entry 0 index in
      let value = String.sub entry (index + 1) (String.length entry - index - 1) in
      (name, value)

let build_environment variables =
  let table = Hashtbl.create 64 in
  Unix.environment ()
  |> Array.iter (fun entry ->
         let name, value = split_environment_entry entry in
         Hashtbl.replace table name value);
  List.iter (fun variable -> Hashtbl.replace table variable.name variable.value) variables;
  Hashtbl.fold (fun name value acc -> (name ^ "=" ^ value) :: acc) table [] |> Array.of_list

let environment_value name environment =
  let prefix = name ^ "=" in
  let prefix_length = String.length prefix in
  Array.find_map
    (fun entry ->
      if String.length entry >= prefix_length && String.sub entry 0 prefix_length = prefix then
        Some (String.sub entry prefix_length (String.length entry - prefix_length))
      else
        None)
    environment

let is_executable_file path =
  try
    let stats = Unix.stat path in
    stats.Unix.st_kind = Unix.S_REG && Unix.access path [ Unix.X_OK ] = ()
  with Unix.Unix_error _ | Sys_error _ -> false

let path_separator = ':'

let split_path path =
  let rec loop start index acc =
    if index = String.length path then
      String.sub path start (index - start) :: acc |> List.rev
    else if path.[index] = path_separator then
      loop (index + 1) (index + 1) (String.sub path start (index - start) :: acc)
    else
      loop start (index + 1) acc
  in
  loop 0 0 []

let resolve_command command environment =
  if String.contains command '/' then
    command
  else
    let path = environment_value "PATH" environment |> Option.value ~default:"/bin:/usr/bin" in
    split_path path
    |> List.map (fun directory -> if directory = "" then command else Filename.concat directory command)
    |> List.find_opt is_executable_file
    |> Option.value ~default:command

let close_quietly fd =
  try Unix.close fd with Unix.Unix_error _ -> ()

let read_available fd buffer =
  let chunk = Bytes.create 4096 in
  match Unix.read fd chunk 0 (Bytes.length chunk) with
  | 0 -> false
  | count ->
      Buffer.add_subbytes buffer chunk 0 count;
      true
  | exception Unix.Unix_error ((Unix.EAGAIN | Unix.EWOULDBLOCK | Unix.EINTR), _, _) -> true

let rec read_until_closed stdout_fd stderr_fd stdout_buffer stderr_buffer stdout_open stderr_open =
  if not stdout_open && not stderr_open then
    ()
  else
    let fds = (if stdout_open then [ stdout_fd ] else []) @ (if stderr_open then [ stderr_fd ] else []) in
    let readable, _, _ = Unix.select fds [] [] (-1.0) in
    let stdout_open =
      if stdout_open && List.mem stdout_fd readable then
        let still_open = read_available stdout_fd stdout_buffer in
        if not still_open then close_quietly stdout_fd;
        still_open
      else
        stdout_open
    in
    let stderr_open =
      if stderr_open && List.mem stderr_fd readable then
        let still_open = read_available stderr_fd stderr_buffer in
        if not still_open then close_quietly stderr_fd;
        still_open
      else
        stderr_open
    in
    read_until_closed stdout_fd stderr_fd stdout_buffer stderr_buffer stdout_open stderr_open

let task_status_of_unix_status = function
  | Unix.WEXITED code -> Exited code
  | Unix.WSIGNALED signal -> Signaled signal
  | Unix.WSTOPPED signal -> Stopped signal

let run_task task =
  let stdout_read, stdout_write = Unix.pipe () in
  let stderr_read, stderr_write = Unix.pipe () in
  let environment = build_environment task.environment in
  let argv = Array.of_list (task.command :: task.arguments) in
  let executable = resolve_command task.command environment in
  match Unix.fork () with
  | 0 ->
      close_quietly stdout_read;
      close_quietly stderr_read;
      Unix.dup2 stdout_write Unix.stdout;
      Unix.dup2 stderr_write Unix.stderr;
      close_quietly stdout_write;
      close_quietly stderr_write;
      (try
         (match task.working_directory with
         | None -> ()
         | Some directory -> Unix.chdir directory);
         Unix.execve executable argv environment
       with
      | Unix.Unix_error (error, function_name, argument) ->
          Printf.eprintf "failed to execute %s: %s (%s: %s)\n%!" task.command (Unix.error_message error) function_name argument;
          exit 127)
  | child_pid ->
      close_quietly stdout_write;
      close_quietly stderr_write;
      Unix.set_nonblock stdout_read;
      Unix.set_nonblock stderr_read;
      let stdout_buffer = Buffer.create 4096 in
      let stderr_buffer = Buffer.create 4096 in
      read_until_closed stdout_read stderr_read stdout_buffer stderr_buffer true true;
      let _, status = Unix.waitpid [] child_pid in
      {
        task;
        stdout = Buffer.contents stdout_buffer;
        stderr = Buffer.contents stderr_buffer;
        status = task_status_of_unix_status status;
      }
  | exception Unix.Unix_error (error, function_name, argument) ->
      close_quietly stdout_read;
      close_quietly stdout_write;
      close_quietly stderr_read;
      close_quietly stderr_write;
      raise (Process_error (Printf.sprintf "%s(%s): %s" function_name argument (Unix.error_message error)))

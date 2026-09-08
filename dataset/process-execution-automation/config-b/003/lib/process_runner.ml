type result =
  { command : Operation.command
  ; stdout : string
  ; stderr : string
  ; exit_code : int
  }

let read_all path =
  let channel = open_in_bin path in
  Fun.protect
    ~finally:(fun () -> close_in_noerr channel)
    (fun () ->
      let length = in_channel_length channel in
      really_input_string channel length)

let waitpid_no_intr pid =
  let rec loop () =
    try Unix.waitpid [] pid with
    | Unix.Unix_error (Unix.EINTR, _, _) -> loop ()
  in
  loop ()

let exit_code_of_status = function
  | Unix.WEXITED code -> code
  | Unix.WSIGNALED signal -> 128 + signal
  | Unix.WSTOPPED signal -> 128 + signal

let with_temp_output_files f =
  let stdout_path = Filename.temp_file "backup_runner_stdout_" ".log" in
  let stderr_path = Filename.temp_file "backup_runner_stderr_" ".log" in
  Fun.protect
    ~finally:(fun () ->
      (try Sys.remove stdout_path with Sys_error _ -> ());
      (try Sys.remove stderr_path with Sys_error _ -> ()))
    (fun () -> f stdout_path stderr_path)

let close_noerr fd =
  try Unix.close fd with
  | Unix.Unix_error _ -> ()

let run command =
  with_temp_output_files @@ fun stdout_path stderr_path ->
  let stdout_fd = Unix.openfile stdout_path [ Unix.O_WRONLY; Unix.O_TRUNC ] 0o600 in
  let stderr_fd = Unix.openfile stderr_path [ Unix.O_WRONLY; Unix.O_TRUNC ] 0o600 in
  let stdin_fd = Unix.openfile Filename.null [ Unix.O_RDONLY ] 0 in
  try
    let pid = Unix.create_process command.Operation.program command.argv stdin_fd stdout_fd stderr_fd in
    close_noerr stdin_fd;
    close_noerr stdout_fd;
    close_noerr stderr_fd;
    let _, status = waitpid_no_intr pid in
    { command
    ; stdout = read_all stdout_path
    ; stderr = read_all stderr_path
    ; exit_code = exit_code_of_status status
    }
  with exn ->
    close_noerr stdin_fd;
    close_noerr stdout_fd;
    close_noerr stderr_fd;
    { command
    ; stdout = ""
    ; stderr = Printexc.to_string exn
    ; exit_code = 127
    }

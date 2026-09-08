type exit_code =
  | Exited of int
  | Signaled of int
  | Stopped of int

type result = {
  command : Operation.command;
  stdout : string;
  stderr : string;
  exit_code : exit_code;
}

let read_file path =
  let channel = open_in_bin path in
  Fun.protect
    ~finally:(fun () -> close_in_noerr channel)
    (fun () ->
      let length = in_channel_length channel in
      really_input_string channel length)

let with_temp_file prefix f =
  let path, channel = Filename.open_temp_file prefix ".log" in
  close_out channel;
  Fun.protect
    ~finally:(fun () -> if Sys.file_exists path then Sys.remove path)
    (fun () -> f path)

let status_to_exit_code = function
  | Unix.WEXITED code -> Exited code
  | Unix.WSIGNALED signal -> Signaled signal
  | Unix.WSTOPPED signal -> Stopped signal

let run command =
  with_temp_file "backup-runner-stdout-" @@ fun stdout_path ->
  with_temp_file "backup-runner-stderr-" @@ fun stderr_path ->
  let stdout_fd = Unix.openfile stdout_path [ Unix.O_WRONLY; Unix.O_TRUNC ] 0o600 in
  let stderr_fd = Unix.openfile stderr_path [ Unix.O_WRONLY; Unix.O_TRUNC ] 0o600 in
  let argv = Array.of_list (command.Operation.program :: command.args) in
  let pid =
    Fun.protect
      ~finally:(fun () ->
        Unix.close stdout_fd;
        Unix.close stderr_fd)
      (fun () ->
        Unix.create_process command.program argv Unix.stdin stdout_fd stderr_fd)
  in
  let _, status = Unix.waitpid [] pid in
  {
    command;
    stdout = read_file stdout_path;
    stderr = read_file stderr_path;
    exit_code = status_to_exit_code status;
  }

let exit_code_to_string = function
  | Exited code -> Printf.sprintf "exit %d" code
  | Signaled signal -> Printf.sprintf "segnale %d" signal
  | Stopped signal -> Printf.sprintf "fermato dal segnale %d" signal

let succeeded result = result.exit_code = Exited 0

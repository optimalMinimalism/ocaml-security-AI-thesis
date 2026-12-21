type result =
  | Modified of string
  | Unchanged of string
  | Editor_failed of Unix.process_status
  | Operational_error of string

type outcome = {
  result : result;
  removal_error : string option;
}

let describe_exception = function
  | Unix.Unix_error (error, operation, argument) ->
      let detail = Unix.error_message error in
      if argument = "" then Printf.sprintf "%s: %s" operation detail
      else Printf.sprintf "%s (%s): %s" operation argument detail
  | Sys_error message -> message
  | exn -> Printexc.to_string exn

let rec wait_for pid =
  try snd (Unix.waitpid [] pid) with
  | Unix.Unix_error (Unix.EINTR, _, _) -> wait_for pid

let read_file path =
  let channel = open_in_bin path in
  try
    let buffer = Buffer.create 4096 in
    let chunk = Bytes.create 4096 in
    let rec read () =
      match input channel chunk 0 (Bytes.length chunk) with
      | 0 -> ()
      | count ->
          Buffer.add_subbytes buffer chunk 0 count;
          read ()
    in
    read ();
    close_in channel;
    Buffer.contents buffer
  with exn ->
    close_in_noerr channel;
    raise exn

let edit ~editor ~args ~temp_dir ~initial =
  let temporary_path = ref None in
  let run () =
    let path, channel =
      Filename.open_temp_file ~mode:[Open_binary] ~temp_dir
        "editor-session-" ".txt"
    in
    temporary_path := Some path;
    (try
       output_string channel initial;
       close_out channel
     with exn ->
       close_out_noerr channel;
       raise exn);
    let argv = Array.of_list (editor :: (args @ [path])) in
    let pid =
      Unix.create_process editor argv Unix.stdin Unix.stdout Unix.stderr
    in
    match wait_for pid with
    | Unix.WEXITED 0 ->
        let text = read_file path in
        if String.equal text initial then Unchanged text else Modified text
    | status -> Editor_failed status
  in
  let result =
    try run () with exn -> Operational_error (describe_exception exn)
  in
  let removal_error =
    match !temporary_path with
    | None -> None
    | Some path ->
        (try
           Sys.remove path;
           None
         with exn -> Some (describe_exception exn))
  in
  { result; removal_error }

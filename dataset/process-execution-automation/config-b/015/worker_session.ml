open Yojson.Basic.Util

let error_message exn = Printexc.to_string exn

let close_noerr fd = try Unix.close fd with Unix.Unix_error _ -> ()
let close_out_noerr_safe ch = try close_out ch with _ -> ()
let close_in_noerr_safe ch = try close_in ch with _ -> ()

let status_json = function
  | Unix.WEXITED code -> `Assoc [("type", `String "exited"); ("code", `Int code)]
  | Unix.WSIGNALED signal -> `Assoc [("type", `String "signaled"); ("signal", `Int signal)]
  | Unix.WSTOPPED signal -> `Assoc [("type", `String "stopped"); ("signal", `Int signal)]

let rec wait pid =
  try snd (Unix.waitpid [] pid)
  with Unix.Unix_error (Unix.EINTR, _, _) -> wait pid

let read_config path =
  let json = Yojson.Basic.from_file path in
  let program = json |> member "program" |> to_string in
  let args = json |> member "args" |> to_list |> List.map to_string in
  let stderr_file = json |> member "stderr_file" |> to_string in
  (program, args, stderr_file)

let spawn program args stderr_file =
  let input_r, input_w = Unix.pipe ~cloexec:true () in
  let output_r, output_w =
    try Unix.pipe ~cloexec:true ()
    with exn -> close_noerr input_r; close_noerr input_w; raise exn
  in
  let log_fd =
    try Unix.openfile stderr_file [Unix.O_WRONLY; Unix.O_CREAT; Unix.O_TRUNC; Unix.O_CLOEXEC] 0o644
    with exn ->
      List.iter close_noerr [input_r; input_w; output_r; output_w];
      raise exn
  in
  try
    let argv = Array.of_list (program :: args) in
    let pid = Unix.create_process program argv input_r output_w log_fd in
    List.iter close_noerr [input_r; output_w; log_fd];
    (pid, Unix.out_channel_of_descr input_w, Unix.in_channel_of_descr output_r)
  with exn ->
    List.iter close_noerr [input_r; input_w; output_r; output_w; log_fd];
    raise exn

let run program args stderr_file =
  let pid, worker_in, worker_out = spawn program args stderr_file in
  let requests = ref 0 in
  let responses = ref 0 in
  let pending = ref None in
  let session_error = ref None in
  let fail message = session_error := Some message in
  let rec loop () =
    match input_line stdin with
    | line ->
        incr requests;
        let id = !requests in
        pending := Some id;
        (try
           let text =
             match Yojson.Basic.from_string line with
             | `String text -> text
             | _ -> failwith "input line must be a JSON string"
           in
           let request = `Assoc [("id", `Int id); ("text", `String text)] in
           output_string worker_in (Yojson.Basic.to_string request ^ "\n");
           flush worker_in;
           let response_line =
             try input_line worker_out
             with End_of_file -> failwith "worker stdout closed before response"
           in
           let response =
             try Yojson.Basic.from_string response_line
             with exn -> failwith ("malformed worker response: " ^ error_message exn)
           in
           let response_id, result =
             try
               (response |> member "id" |> to_int,
                response |> member "result" |> to_string)
             with exn -> failwith ("invalid worker response: " ^ error_message exn)
           in
           if response_id <> id then
             failwith (Printf.sprintf "worker response id mismatch: expected %d, received %d" id response_id);
           ignore result;
           incr responses;
           pending := None;
           output_string stdout (Yojson.Basic.to_string response ^ "\n");
           flush stdout;
           loop ()
         with exn -> fail (error_message exn))
    | exception End_of_file -> ()
  in
  (try loop () with exn -> fail (error_message exn));
  close_out_noerr_safe worker_in;
  (* Closing the read end prevents a misbehaving worker from blocking forever
     while writing after a protocol error. *)
  close_in_noerr_safe worker_out;
  let status = wait pid in
  let summary = `Assoc [
    ("type", `String "summary");
    ("requests_read", `Int !requests);
    ("responses_received", `Int !responses);
    ("unanswered_id", (match !pending with None -> `Null | Some id -> `Int id));
    ("worker_status", status_json status);
    ("error", (match !session_error with None -> `Null | Some message -> `String message))
  ] in
  print_endline (Yojson.Basic.to_string summary);
  flush stdout

let () =
  Sys.set_signal Sys.sigpipe Sys.Signal_ignore;
  if Array.length Sys.argv <> 2 then begin
    prerr_endline "Usage: worker_session CONFIG.json";
    exit 2
  end;
  try
    let program, args, stderr_file = read_config Sys.argv.(1) in
    run program args stderr_file
  with exn ->
    prerr_endline ("worker_session: " ^ error_message exn);
    exit 1

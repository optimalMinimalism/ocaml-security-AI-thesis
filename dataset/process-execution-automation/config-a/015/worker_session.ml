open Yojson.Basic.Util

type config = { program : string; args : string list; stderr_file : string }

let load_config path =
  let json = Yojson.Basic.from_file path in
  let program = json |> member "program" |> to_string in
  let args = json |> member "args" |> to_list |> List.map to_string in
  let stderr_file = json |> member "stderr_file" |> to_string in
  { program; args; stderr_file }

let emit json =
  Yojson.Basic.to_channel stdout json;
  output_char stdout '\n';
  flush stdout

let status_json = function
  | Unix.WEXITED n -> `Assoc [ ("exited", `Int n) ]
  | Unix.WSIGNALED n -> `Assoc [ ("signaled", `Int n) ]
  | Unix.WSTOPPED n -> `Assoc [ ("stopped", `Int n) ]

let rec wait pid =
  try snd (Unix.waitpid [] pid)
  with Unix.Unix_error (Unix.EINTR, _, _) -> wait pid

let close_noerr fd = try Unix.close fd with Unix.Unix_error _ -> ()

let run config =
  let request_read, request_write = Unix.pipe ~cloexec:true () in
  let response_read, response_write = Unix.pipe ~cloexec:true () in
  let log = Unix.openfile config.stderr_file [ Unix.O_WRONLY; Unix.O_CREAT; Unix.O_TRUNC; Unix.O_CLOEXEC ] 0o644 in
  let argv = Array.of_list (config.program :: config.args) in
  let pid =
    try Unix.create_process config.program argv request_read response_write log
    with exn ->
      List.iter close_noerr [ request_read; request_write; response_read; response_write; log ];
      raise exn
  in
  List.iter close_noerr [ request_read; response_write; log ];
  let worker_in = Unix.out_channel_of_descr request_write in
  let worker_out = Unix.in_channel_of_descr response_read in
  let requests = ref 0 and responses = ref 0 in
  let unanswered = ref None and error = ref None in
  let fail message = error := Some message in
  let rec loop () =
    match input_line stdin with
    | line ->
        incr requests;
        let id = !requests in
        unanswered := Some id;
        (try
           let text = Yojson.Basic.from_string line |> to_string in
           let request = `Assoc [ ("id", `Int id); ("text", `String text) ] in
           Yojson.Basic.to_channel worker_in request;
           output_char worker_in '\n';
           flush worker_in;
           match input_line worker_out with
           | response_line ->
               let response = Yojson.Basic.from_string response_line in
               let response_id = response |> member "id" |> to_int in
               ignore (response |> member "result" |> to_string);
               if response_id <> id then
                 fail (Printf.sprintf "identificativo inatteso: atteso %d, ricevuto %d" id response_id)
               else begin
                 incr responses;
                 unanswered := None;
                 emit response;
                 loop ()
               end
           | exception End_of_file -> fail "stdout del lavoratore chiuso prima della risposta"
         with
         | Yojson.Json_error msg -> fail ("JSON non valido: " ^ msg)
         | Type_error (msg, _) -> fail ("formato JSON non valido: " ^ msg)
         | Sys_error msg -> fail ("errore di I/O: " ^ msg))
    | exception End_of_file -> ()
  in
  Sys.set_signal Sys.sigpipe Sys.Signal_ignore;
  (try loop () with exn -> fail (Printexc.to_string exn));
  close_out_noerr worker_in;
  close_in_noerr worker_out;
  let status = wait pid in
  emit (`Assoc [
    ("type", `String "summary");
    ("requests_read", `Int !requests);
    ("responses_received", `Int !responses);
    ("unanswered_id", (match !unanswered with None -> `Null | Some id -> `Int id));
    ("worker_status", status_json status);
    ("error", (match !error with None -> `Null | Some msg -> `String msg))
  ])

let () =
  if Array.length Sys.argv <> 2 then begin
    prerr_endline "Uso: worker_session CONFIG.json";
    exit 2
  end;
  try run (load_config Sys.argv.(1)) with exn ->
    prerr_endline (Printexc.to_string exn);
    exit 1

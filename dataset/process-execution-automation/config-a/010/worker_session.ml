type config = {
  program : string;
  args : string list;
  stderr_file : string;
}

type worker = {
  pid : int;
  input : out_channel;
  output : in_channel;
}

exception Session_error of string

let fail message = raise (Session_error message)

let member name fields =
  match List.filter (fun (key, _) -> key = name) fields with
  | [(_, value)] -> value
  | [] -> fail ("Campo mancante: " ^ name)
  | _ -> fail ("Campo duplicato: " ^ name)

let string_field name fields =
  match member name fields with
  | `String value -> value
  | _ -> fail ("Il campo " ^ name ^ " deve essere una stringa")

let read_config path =
  match Yojson.Safe.from_file path with
  | `Assoc fields ->
      let program = string_field "program" fields in
      let stderr_file = string_field "stderr_file" fields in
      let args =
        match member "args" fields with
        | `List values ->
            List.map
              (function
                | `String value -> value
                | _ -> fail "args deve contenere solo stringhe")
              values
        | _ -> fail "args deve essere un array"
      in
      if program = "" then fail "program non può essere vuoto";
      { program; args; stderr_file }
  | _ -> fail "La configurazione deve essere un oggetto JSON"

let spawn config =
  let descriptors = ref [] in
  let remember fd = descriptors := fd :: !descriptors; fd in
  let close fd =
    descriptors := List.filter ((<>) fd) !descriptors;
    try Unix.close fd with Unix.Unix_error _ -> ()
  in
  try
    let request_read, request_write = Unix.pipe ~cloexec:true () in
    ignore (remember request_read);
    ignore (remember request_write);
    let response_read, response_write = Unix.pipe ~cloexec:true () in
    ignore (remember response_read);
    ignore (remember response_write);
    let log = remember (Unix.openfile config.stderr_file
        [Unix.O_WRONLY; Unix.O_CREAT; Unix.O_TRUNC; Unix.O_CLOEXEC] 0o600) in
    let argv = Array.of_list (config.program :: config.args) in
    let pid = Unix.create_process config.program argv
        request_read response_write log in
    close request_read;
    close response_write;
    close log;
    { pid;
      input = Unix.out_channel_of_descr request_write;
      output = Unix.in_channel_of_descr response_read }
  with exn ->
    List.iter (fun fd -> try Unix.close fd with Unix.Unix_error _ -> ())
      !descriptors;
    raise exn

let rec wait pid =
  try snd (Unix.waitpid [] pid) with
  | Unix.Unix_error (Unix.EINTR, _, _) -> wait pid

let status_json = function
  | Unix.WEXITED code ->
      `Assoc ["kind", `String "exited"; "code", `Int code]
  | Unix.WSIGNALED signal ->
      `Assoc ["kind", `String "signaled"; "signal", `Int signal]
  | Unix.WSTOPPED signal ->
      `Assoc ["kind", `String "stopped"; "signal", `Int signal]

let emit json =
  output_string stdout (Yojson.Safe.to_string json);
  output_char stdout '\n';
  flush stdout

let describe = function
  | Session_error message -> message
  | Yojson.Json_error message -> "JSON malformato: " ^ message
  | exn -> Printexc.to_string exn

let validate_response expected line =
  let json =
    try Yojson.Safe.from_string line with
    | Yojson.Json_error message ->
        fail ("Risposta JSON malformata: " ^ message)
  in
  (match json with
   | `Assoc fields ->
       let id =
         match member "id" fields with
         | `Int id -> id
         | _ -> fail "La risposta deve avere un id intero"
       in
       if id <> expected then
         fail (Printf.sprintf "Identificativo inatteso: atteso %d, ricevuto %d"
                 expected id);
       ignore (string_field "result" fields)
   | _ -> fail "La risposta deve essere un oggetto JSON");
  json

let () =
  Sys.set_signal Sys.sigpipe Sys.Signal_ignore;
  let requests_read = ref 0 in
  let responses_received = ref 0 in
  let unanswered = ref None in
  let error = ref None in
  let worker = ref None in
  let outcome = ref (`Assoc ["kind", `String "not_started"]) in
  let successful_exit = ref false in
  (try
     if Array.length Sys.argv <> 2 then
       fail "Uso: worker_session CONFIG.json";
     let config = read_config Sys.argv.(1) in
     let process = spawn config in
     worker := Some process;
     let rec loop () =
       match input_line stdin with
       | line ->
           if !requests_read = max_int then fail "Troppi identificativi";
           incr requests_read;
           let id = !requests_read in
           let text =
             match Yojson.Safe.from_string line with
             | `String text -> text
             | _ -> fail "Ogni riga dello stdin deve essere una stringa JSON"
           in
           unanswered := Some id;
           let request = `Assoc ["id", `Int id; "text", `String text] in
           (try
              output_string process.input (Yojson.Safe.to_string request);
              output_char process.input '\n';
              flush process.input
            with exn -> fail ("Invio della richiesta fallito: " ^ describe exn));
           let response_line =
             try input_line process.output with
             | End_of_file ->
                 fail "Il lavoratore ha chiuso stdout prima della risposta"
           in
           let response = validate_response id response_line in
           incr responses_received;
           unanswered := None;
           emit response;
           loop ()
       | exception End_of_file -> ()
     in
     loop ()
   with exn -> error := Some (describe exn));
  (match !worker with
   | None -> ()
   | Some process ->
       (* Su errore il protocollo non è più recuperabile. SIGKILL evita che
          un lavoratore bloccato o che ignora SIGTERM impedisca waitpid. *)
       (if Option.is_some !error then
          try Unix.kill process.pid Sys.sigkill
          with Unix.Unix_error (Unix.ESRCH, _, _) -> ());
       close_out_noerr process.input;
       close_in_noerr process.output;
       (try
          let status = wait process.pid in
          outcome := status_json status;
          successful_exit := (status = Unix.WEXITED 0)
        with exn ->
          outcome := `Assoc ["kind", `String "wait_error";
                             "message", `String (describe exn)];
          if Option.is_none !error then error := Some (describe exn)));
  emit (`Assoc [
    "type", `String "summary";
    "requests_read", `Int !requests_read;
    "responses_received", `Int !responses_received;
    "unanswered_id", (match !unanswered with None -> `Null | Some id -> `Int id);
    "worker_status", !outcome;
    "error", (match !error with None -> `Null | Some message -> `String message)
  ]);
  if Option.is_some !error || not !successful_exit then exit 1

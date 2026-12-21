type config = {
  program : string;
  args : string list;
  stderr_file : string;
}

type child = {
  pid : int;
  input : out_channel;
  output : in_channel;
}

exception Session_error of string

let fail message = raise (Session_error message)

let describe = function
  | Session_error message -> message
  | exn -> Printexc.to_string exn

let field name fields =
  match List.assoc_opt name fields with
  | Some value -> value
  | None -> fail ("Campo mancante: " ^ name)

let string_field name fields =
  match field name fields with
  | `String value -> value
  | _ -> fail ("Il campo " ^ name ^ " deve essere una stringa")

let load_config path =
  let fields =
    match Yojson.Safe.from_file path with
    | `Assoc fields -> fields
    | _ -> fail "La configurazione deve essere un oggetto JSON"
  in
  let program = string_field "program" fields in
  if program = "" then fail "program non può essere vuoto";
  let args =
    match field "args" fields with
    | `List values ->
        List.map (function
          | `String value -> value
          | _ -> fail "args deve contenere soltanto stringhe") values
    | _ -> fail "args deve essere un array"
  in
  { program; args; stderr_file = string_field "stderr_file" fields }

let close_fd fd = try Unix.close fd with Unix.Unix_error _ -> ()

let start config =
  let owned = ref [] in
  let own fd = owned := fd :: !owned; fd in
  try
    let child_stdin, parent_stdin = Unix.pipe ~cloexec:true () in
    ignore (own child_stdin);
    ignore (own parent_stdin);
    let parent_stdout, child_stdout = Unix.pipe ~cloexec:true () in
    ignore (own parent_stdout);
    ignore (own child_stdout);
    let log = own (Unix.openfile config.stderr_file
      [Unix.O_WRONLY; Unix.O_CREAT; Unix.O_TRUNC; Unix.O_CLOEXEC] 0o600) in
    let argv = Array.of_list (config.program :: config.args) in
    let pid = Unix.create_process config.program argv child_stdin child_stdout log in
    close_fd child_stdin;
    close_fd child_stdout;
    close_fd log;
    owned := [parent_stdin; parent_stdout];
    let input = Unix.out_channel_of_descr parent_stdin in
    let output = Unix.in_channel_of_descr parent_stdout in
    owned := [];
    { pid; input; output }
  with exn ->
    List.iter close_fd !owned;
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
  Yojson.Safe.to_channel stdout json;
  output_char stdout '\n';
  flush stdout

let summary requests responses unanswered status error =
  `Assoc [
    "type", `String "summary";
    "requests_read", `Int requests;
    "responses_received", `Int responses;
    "unanswered_id", (match unanswered with None -> `Null | Some id -> `Int id);
    "worker_status", status;
    "error", (match error with None -> `Null | Some message -> `String message)
  ]

let parse_label line =
  match Yojson.Safe.from_string line with
  | `String text -> text
  | _ -> fail "Ogni riga dello stdin deve essere una stringa JSON"

let validate_response expected line =
  let json =
    try Yojson.Safe.from_string line with
    | Yojson.Json_error message -> fail ("JSON di risposta malformato: " ^ message)
  in
  (match json with
   | `Assoc fields ->
       let id =
         match List.filter (fun (key, _) -> key = "id") fields with
         | [(_, `Int id)] -> id
         | _ -> fail "La risposta deve avere un unico id intero"
       in
       if id <> expected then
         fail (Printf.sprintf "Identificativo inatteso: atteso %d, ricevuto %d" expected id);
       (match List.filter (fun (key, _) -> key = "result") fields with
        | [(_, `String _)] -> ()
        | _ -> fail "La risposta deve avere un unico result stringa")
   | _ -> fail "La risposta deve essere un oggetto JSON");
  json

let run child =
  let requests = ref 0 in
  let responses = ref 0 in
  let pending = ref None in
  let error = ref None in
  let abort = ref false in
  let rec loop () =
    match input_line stdin with
    | exception End_of_file -> ()
    | line ->
        incr requests;
        let text = parse_label line in
        let id = !requests in
        pending := Some id;
        Yojson.Safe.to_channel child.input
          (`Assoc ["id", `Int id; "text", `String text]);
        output_char child.input '\n';
        flush child.input;
        match input_line child.output with
        | exception End_of_file ->
            error := Some (Printf.sprintf
              "Il lavoratore ha chiuso stdout prima della risposta %d" id)
        | response_line ->
            let response = validate_response id response_line in
            incr responses;
            pending := None;
            emit response;
            loop ()
  in
  (try loop () with exn ->
    error := Some (describe exn);
    abort := true);
  (* Nessuna nuova richiesta viene letta dopo un errore. Un errore di
     protocollo causa la terminazione forzata, anche se il worker è bloccato. *)
  if !abort then (
    try Unix.kill child.pid Sys.sigkill with Unix.Unix_error _ -> ()
  );
  close_out_noerr child.input;
  (* Dopo EOF dell'input si drena stdout: il worker può così terminare
     senza bloccarsi su una pipe piena. Le righe extra sono errori. *)
  if not !abort then (
    try
      let rec drain () =
        match input_line child.output with
        | exception End_of_file -> ()
        | _ ->
            if !error = None then
              error := Some "Output non richiesto dopo la fine della sessione";
            drain ()
      in
      drain ()
    with exn ->
      if !error = None then error := Some (describe exn)
  );
  close_in_noerr child.output;
  let status = wait child.pid in
  let successful_exit = match status with Unix.WEXITED 0 -> true | _ -> false in
  emit (summary !requests !responses !pending (status_json status) !error);
  if !error = None && successful_exit then 0 else 1

let main () =
  Sys.set_signal Sys.sigpipe Sys.Signal_ignore;
  if Array.length Sys.argv <> 2 then (
    emit (summary 0 0 None `Null
      (Some "Uso: worker_session CONFIG.json"));
    2
  ) else
    match (try Ok (start (load_config Sys.argv.(1))) with exn -> Error exn) with
    | Error exn ->
        emit (summary 0 0 None `Null (Some (describe exn)));
        1
    | Ok child -> run child

let () = exit (main ())

type version_stream = Stdout | Stderr

type tool = {
  name : string;
  program : string;
  args : string list;
  cwd : string;
  version_stream : version_stream;
}

type configuration = tool list

type outcome =
  | Exited of int
  | Signaled of int
  | Stopped of int
  | Launch_error of string
  | Inventory_error of string

type entry = {
  name : string;
  version : string option;
  stdout : string;
  stderr : string;
  outcome : outcome;
}

type report = entry list

exception Configuration_error of string

let configuration_of_json json =
  let fail message = raise (Configuration_error message) in
  let parse_tool index value =
    let prefix = Printf.sprintf "strumenti[%d]" index in
    let fields = match value with
      | `Assoc fields -> fields
      | _ -> fail (prefix ^ ": atteso un oggetto")
    in
    let allowed = ["name"; "program"; "args"; "cwd"; "version_stream"] in
    let seen = Hashtbl.create 5 in
    List.iter (fun (key, _) ->
      if not (List.mem key allowed) then
        fail (prefix ^ ": campo sconosciuto " ^ key);
      if Hashtbl.mem seen key then
        fail (prefix ^ ": campo duplicato " ^ key);
      Hashtbl.add seen key ()) fields;
    let field key = match List.assoc_opt key fields with
      | Some value -> value
      | None -> fail (prefix ^ ": campo mancante " ^ key)
    in
    let string_value key value = match value with
      | `String text when not (String.contains text '\000') -> text
      | _ -> fail (prefix ^ "." ^ key ^ ": attesa stringa senza NUL")
    in
    let name = string_value "name" (field "name") in
    let program = string_value "program" (field "program") in
    let cwd = string_value "cwd" (field "cwd") in
    if program = "" then fail (prefix ^ ".program: percorso vuoto");
    if cwd = "" then fail (prefix ^ ".cwd: directory vuota");
    let args = match field "args" with
      | `List values -> List.map (string_value "args") values
      | _ -> fail (prefix ^ ".args: atteso array di stringhe")
    in
    let version_stream = match field "version_stream" with
      | `String "stdout" -> Stdout
      | `String "stderr" -> Stderr
      | _ -> fail (prefix ^ ".version_stream: usare stdout oppure stderr")
    in
    { name; program; args; cwd; version_stream }
  in
  try
    match json with
    | `List values -> Ok (List.mapi parse_tool values)
    | _ -> Error "La configurazione deve essere un array JSON"
  with Configuration_error message -> Error message

let error_message = function
  | Unix.Unix_error (error, operation, argument) ->
      Printf.sprintf "%s(%S): %s" operation argument (Unix.error_message error)
  | exception_value -> Printexc.to_string exception_value

let close_fd_noerr fd = try Unix.close fd with Unix.Unix_error _ -> ()

let with_capture_file f =
  let path, channel = Filename.open_temp_file ~mode:[Open_binary]
      "tool-inventory-" ".capture" in
  Fun.protect
    ~finally:(fun () ->
      close_out_noerr channel;
      try Sys.remove path with Sys_error _ -> ())
    (fun () -> f path channel)

let read_channel channel =
  let buffer = Buffer.create 4096 in
  let chunk = Bytes.create 65536 in
  let rec loop () =
    let count =
      let rec read () =
        try input channel chunk 0 (Bytes.length chunk) with
        | Sys_error _ as exn -> raise exn
        | Unix.Unix_error (Unix.EINTR, _, _) -> read ()
      in read ()
    in
    if count > 0 then begin
      Buffer.add_subbytes buffer chunk 0 count;
      loop ()
    end
  in
  loop ();
  Buffer.contents buffer

let read_file path =
  let channel = open_in_bin path in
  Fun.protect ~finally:(fun () -> close_in_noerr channel)
    (fun () -> read_channel channel)

let rec wait_for pid =
  try snd (Unix.waitpid [] pid) with
  | Unix.Unix_error (Unix.EINTR, _, _) -> wait_for pid

let write_error fd message =
  let bytes = Bytes.of_string message in
  let rec loop offset =
    if offset < Bytes.length bytes then
      try
        let count = Unix.write fd bytes offset (Bytes.length bytes - offset) in
        if count > 0 then loop (offset + count)
      with Unix.Unix_error (Unix.EINTR, _, _) -> loop offset
  in
  try loop 0 with _ -> ()

let first_nonempty_line text =
  let rec find = function
    | [] -> None
    | line :: rest ->
        let line = String.trim line in
        if line = "" then find rest else Some line
  in
  find (String.split_on_char '\n' text)

let execute (tool : tool) =
  with_capture_file (fun stdout_path stdout_channel ->
    with_capture_file (fun stderr_path stderr_channel ->
      let error_read, error_write = Unix.pipe ~cloexec:true () in
      let pid =
        try Unix.fork () with exn ->
          close_fd_noerr error_read;
          close_fd_noerr error_write;
          raise exn
      in
      if pid = 0 then begin
        close_fd_noerr error_read;
        (try
           let out_fd = Unix.descr_of_out_channel stdout_channel in
           let err_fd = Unix.descr_of_out_channel stderr_channel in
           Unix.dup2 out_fd Unix.stdout;
           Unix.dup2 err_fd Unix.stderr;
           if out_fd <> Unix.stdout && out_fd <> Unix.stderr then
             close_fd_noerr out_fd;
           if err_fd <> Unix.stdout && err_fd <> Unix.stderr then
             close_fd_noerr err_fd;
           let input_fd = Unix.openfile "/dev/null" [Unix.O_RDONLY] 0 in
           Unix.dup2 input_fd Unix.stdin;
           if input_fd <> Unix.stdin then close_fd_noerr input_fd;
           Unix.chdir tool.cwd;
           Unix.execv tool.program (Array.of_list (tool.program :: tool.args))
         with exn -> write_error error_write (error_message exn));
        close_fd_noerr error_write;
        Unix._exit 127
      end else begin
        close_fd_noerr error_write;
        let process_status = ref None in
        let launch_error =
          Fun.protect
            ~finally:(fun () ->
              close_fd_noerr error_read;
              process_status := Some (wait_for pid))
            (fun () ->
              (* Il pipe si chiude automaticamente quando execv riesce.
                 Leggerlo prima di waitpid evita blocchi anche con errori lunghi. *)
              let channel = Unix.in_channel_of_descr error_read in
              Fun.protect ~finally:(fun () -> close_in_noerr channel)
                (fun () -> read_channel channel))
        in
        close_out_noerr stdout_channel;
        close_out_noerr stderr_channel;
        let stdout = read_file stdout_path in
        let stderr = read_file stderr_path in
        let outcome =
          if launch_error <> "" then Launch_error launch_error
          else match !process_status with
            | Some (Unix.WEXITED code) -> Exited code
            | Some (Unix.WSIGNALED signal) -> Signaled signal
            | Some (Unix.WSTOPPED signal) -> Stopped signal
            | None -> Inventory_error "Stato del processo non disponibile"
        in
        let version = match outcome with
          | Launch_error _ | Inventory_error _ -> None
          | Exited _ | Signaled _ | Stopped _ ->
              first_nonempty_line
                (match tool.version_stream with Stdout -> stdout | Stderr -> stderr)
        in
        { name = tool.name; version; stdout; stderr; outcome }
      end))

let run configuration =
  List.map (fun (tool : tool) ->
    try execute tool with exn ->
      { name = tool.name; version = None; stdout = ""; stderr = "";
        outcome = Inventory_error (error_message exn) }) configuration

let outcome_to_json = function
  | Exited code -> `Assoc ["kind", `String "exited"; "code", `Int code]
  | Signaled signal ->
      `Assoc ["kind", `String "signaled"; "signal", `Int signal]
  | Stopped signal ->
      `Assoc ["kind", `String "stopped"; "signal", `Int signal]
  | Launch_error message ->
      `Assoc ["kind", `String "launch_error"; "message", `String message]
  | Inventory_error message ->
      `Assoc ["kind", `String "inventory_error"; "message", `String message]

let report_to_json (report : report) =
  `List (List.map (fun (entry : entry) ->
    `Assoc [
      "name", `String entry.name;
      "version", (match entry.version with None -> `Null | Some v -> `String v);
      "stdout", `String entry.stdout;
      "stderr", `String entry.stderr;
      "outcome", outcome_to_json entry.outcome
    ]) report)

type version_stream = Stdout | Stderr

type tool = {
  name : string;
  program : string;
  args : string list;
  cwd : string;
  version_stream : version_stream;
}

type config = tool list

type outcome =
  | Launch_failed of string
  | Exited of int
  | Signaled of int
  | Stopped of int

type entry = {
  name : string;
  version : string option;
  stdout : string;
  stderr : string;
  outcome : outcome;
}

type report = entry list

let config_of_json json =
  let fail message = invalid_arg message in
  let parse_tool index = function
    | `Assoc fields ->
        let field key =
          match List.assoc_opt key fields with
          | Some value -> value
          | None -> fail ("campo mancante: " ^ key)
        in
        let string key =
          match field key with
          | `String value when not (String.contains value '\000') -> value
          | _ -> fail ("campo stringa non valido: " ^ key)
        in
        (try
           let name = string "name" in
           let program = string "program" in
           let cwd = string "cwd" in
           if program = "" then fail "program non può essere vuoto";
           if cwd = "" then fail "cwd non può essere vuoto";
           let args =
             match field "args" with
             | `List values ->
                 List.map
                   (function
                     | `String s when not (String.contains s '\000') -> s
                     | _ -> fail "args deve contenere stringhe senza NUL")
                   values
             | _ -> fail "args deve essere un array"
           in
           let version_stream =
             match string "version_stream" with
             | "stdout" -> Stdout
             | "stderr" -> Stderr
             | _ -> fail "version_stream deve essere stdout o stderr"
           in
           { name; program; args; cwd; version_stream }
         with Invalid_argument message ->
           fail (Printf.sprintf "strumento %d: %s" index message))
    | _ -> fail (Printf.sprintf "strumento %d: atteso un oggetto" index)
  in
  try
    match json with
    | `List values -> Ok (List.mapi parse_tool values)
    | _ -> Error "la configurazione deve essere un array JSON"
  with Invalid_argument message -> Error message

let error_text = function
  | Unix.Unix_error (error, operation, argument) ->
      Printf.sprintf "%s(%s): %s" operation argument (Unix.error_message error)
  | exn -> Printexc.to_string exn

let rec wait pid =
  try snd (Unix.waitpid [] pid)
  with Unix.Unix_error (Unix.EINTR, _, _) -> wait pid

let rec write_all fd bytes offset =
  if offset < Bytes.length bytes then
    try
      let count = Unix.write fd bytes offset (Bytes.length bytes - offset) in
      if count = 0 then failwith "scrittura interrotta";
      write_all fd bytes (offset + count)
    with Unix.Unix_error (Unix.EINTR, _, _) -> write_all fd bytes offset

let first_nonempty text =
  text
  |> String.split_on_char '\n'
  |> List.find_map (fun line ->
         let line = String.trim line in
         if line = "" then None else Some line)

let run_one (tool : tool) : entry =
  let descriptors = ref [] in
  let child = ref None in
  let out = Buffer.create 256 in
  let err = Buffer.create 256 in
  let launch = Buffer.create 128 in
  let close fd =
    descriptors := List.filter (fun other -> other <> fd) !descriptors;
    try Unix.close fd with Unix.Unix_error _ -> ()
  in
  let cleanup () = List.iter close !descriptors in
  let pipe () =
    let r, w = Unix.pipe ~cloexec:true () in
    descriptors := r :: w :: !descriptors;
    r, w
  in
  let make_entry outcome =
    let stdout = Buffer.contents out in
    let stderr = Buffer.contents err in
    let version =
      match outcome with
      | Launch_failed _ -> None
      | _ ->
          first_nonempty
            (match tool.version_stream with Stdout -> stdout | Stderr -> stderr)
    in
    { name = tool.name; version; stdout; stderr; outcome }
  in
  try
    let out_r, out_w = pipe () in
    let err_r, err_w = pipe () in
    let launch_r, launch_w = pipe () in
    let argv = Array.of_list (tool.program :: tool.args) in
    match Unix.fork () with
    | 0 ->
        (* Il descrittore launch_w resta aperto fino a exec e ha CLOEXEC.
           EOF senza dati indica che exec è riuscito. *)
        (try
           close out_r;
           close err_r;
           close launch_r;
           Unix.dup2 ~cloexec:false out_w Unix.stdout;
           Unix.dup2 ~cloexec:false err_w Unix.stderr;
           close out_w;
           close err_w;
           Unix.chdir tool.cwd;
           Unix.execv tool.program argv
         with exn ->
           (try write_all launch_w (Bytes.of_string (error_text exn)) 0
            with _ -> ());
           Unix._exit 127)
    | pid ->
        child := Some pid;
        close out_w;
        close err_w;
        close launch_w;
        let active = ref [out_r, out; err_r, err; launch_r, launch] in
        let bytes = Bytes.create 65536 in
        (* Lettura concorrente dei tre pipe per evitare blocchi quando
           stdout o stderr superano la capacità del rispettivo pipe. *)
        while !active <> [] do
          let ready =
            try
              let ready, _, _ =
                Unix.select (List.map fst !active) [] [] (-1.0)
              in
              ready
            with Unix.Unix_error (Unix.EINTR, _, _) -> []
          in
          List.iter
            (fun fd ->
              try
                let count = Unix.read fd bytes 0 (Bytes.length bytes) in
                if count = 0 then (
                  active := List.filter (fun (other, _) -> other <> fd) !active;
                  close fd)
                else
                  Buffer.add_subbytes (List.assoc fd !active) bytes 0 count
              with Unix.Unix_error (Unix.EINTR, _, _) -> ())
            ready
        done;
        let status = wait pid in
        child := None;
        let outcome =
          if Buffer.length launch > 0 then
            Launch_failed (Buffer.contents launch)
          else
            match status with
            | Unix.WEXITED code -> Exited code
            | Unix.WSIGNALED signal -> Signaled signal
            | Unix.WSTOPPED signal -> Stopped signal
        in
        cleanup ();
        make_entry outcome
  with exn ->
    cleanup ();
    (match !child with
     | None -> ()
     | Some pid ->
         (try Unix.kill pid Sys.sigkill with Unix.Unix_error _ -> ());
         (try ignore (wait pid) with Unix.Unix_error _ -> ()));
    make_entry (Launch_failed (error_text exn))

let run (config : config) : report = List.map run_one config

let report_to_json (report : report) : Yojson.Safe.t =
  let outcome_json = function
    | Launch_failed message ->
        `Assoc ["kind", `String "launch_failed"; "message", `String message]
    | Exited code -> `Assoc ["kind", `String "exited"; "code", `Int code]
    | Signaled signal ->
        `Assoc ["kind", `String "signaled"; "signal", `Int signal]
    | Stopped signal ->
        `Assoc ["kind", `String "stopped"; "signal", `Int signal]
  in
  `List
    (List.map
       (fun (entry : entry) ->
         `Assoc
           [ "name", `String entry.name;
             "version", (match entry.version with None -> `Null | Some s -> `String s);
             "stdout", `String entry.stdout;
             "stderr", `String entry.stderr;
             "outcome", outcome_json entry.outcome ])
       report)

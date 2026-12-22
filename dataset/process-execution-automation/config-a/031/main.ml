open Resource_queue

let emit json =
  Yojson.Safe.to_channel stdout json;
  output_char stdout '\n';
  flush stdout

let reply id = function
  | Ok data -> emit (`Assoc ["type", `String "response"; "request_id", id;
                            "ok", `Bool true; "data", data])
  | Error message -> emit (`Assoc ["type", `String "response"; "request_id", id;
                                  "ok", `Bool false; "error", `String message])

let process_line queue line =
  let id = ref `Null in
  try
    let json = Yojson.Safe.from_string line in
    (match json with
     | `Assoc xs -> (match List.assoc_opt "request_id" xs with
                     | Some value -> id := value | None -> ())
     | _ -> ());
    let request_id, command = command_of_json json in
    reply request_id (handle queue command)
  with
  | Yojson.Json_error s -> reply !id (Error ("Invalid JSON: " ^ s))
  | Invalid_argument s -> reply !id (Error s)

let run config =
  let queue = create config emit in
  Unix.set_nonblock Unix.stdin;
  let input = Buffer.create 4096 in
  let eof = ref false in
  let bytes = Bytes.create 8192 in
  let read_input () =
    try
      let n = Unix.read Unix.stdin bytes 0 (Bytes.length bytes) in
      if n = 0 then eof := true else Buffer.add_subbytes input bytes 0 n
    with
    | Unix.Unix_error ((Unix.EAGAIN | Unix.EWOULDBLOCK | Unix.EINTR),_,_) -> ()
  in
  let rec loop () =
    let fds = descriptors queue in
    let fds = if !eof then fds else Unix.stdin :: fds in
    let pending = Buffer.contents input in
    let has_line = String.contains pending '\n' || (!eof && pending <> "") in
    let readable =
      try let r,_,_ = Unix.select fds [] [] (if has_line then 0.0 else 0.05) in r
      with Unix.Unix_error (Unix.EINTR,_,_) -> [] in
    poll queue readable;
    if not !eof && List.mem Unix.stdin readable then read_input ();
    (* A bounded batch keeps noisy clients from starving child streams. *)
    let text = Buffer.contents input in
    let length = String.length text in
    let offset = ref 0 in
    let count = ref 0 in
    let continue = ref true in
    while !continue && !count < 100 do
      let ending = String.index_from_opt text !offset '\n' in
      match ending with
      | Some last ->
          let line = String.sub text !offset (last - !offset) in
          offset := last+1;
          incr count;
          process_line queue line;
          schedule queue
      | None when !eof && !offset < length ->
          let line = String.sub text !offset (length - !offset) in
          offset := length;
          incr count;
          process_line queue line;
          schedule queue
      | None -> continue := false
    done;
    Buffer.clear input;
    Buffer.add_substring input text !offset (length - !offset);
    if !eof && Buffer.length input = 0 && not queue.closing then shutdown queue;
    schedule queue;
    if finished queue && Buffer.length input = 0 then emit (summary queue)
    else loop ()
  in loop ()

let () =
  Sys.set_signal Sys.sigpipe Sys.Signal_ignore;
  if Array.length Sys.argv <> 2 then begin
    prerr_endline "Usage: resource_service CONFIG.json (via dune: dune exec ./main.exe -- CONFIG.json)";
    exit 2
  end;
  let config =
    try config_of_json (Yojson.Safe.from_file Sys.argv.(1))
    with exn ->
      prerr_endline ("Configuration error: " ^ Printexc.to_string exn);
      exit 2
  in
  run config

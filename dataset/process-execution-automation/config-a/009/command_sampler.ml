external monotonic : unit -> float = "sampler_monotonic"

type config = {
  program : string;
  args : string list;
  samples : int;
  interval : float;
  timeout : float;
  history_file : string;
}

type outcome =
  | Success
  | Exit_code of int
  | Signal of int
  | Timeout
  | Launch_error of string

type sample = {
  started_at : float;
  duration : float;
  stdout : string;
  stderr : string;
  outcome : outcome;
}

let invalid message = invalid_arg ("configurazione: " ^ message)

let load_config path =
  let fields =
    match Yojson.Safe.from_file path with
    | `Assoc fields -> fields
    | _ -> invalid "atteso un oggetto JSON"
  in
  let seen = Hashtbl.create 8 in
  List.iter (fun (key, _) ->
    if Hashtbl.mem seen key then invalid ("campo duplicato: " ^ key);
    Hashtbl.add seen key ()) fields;
  let field key =
    match List.assoc_opt key fields with
    | Some value -> value
    | None -> invalid ("campo mancante: " ^ key)
  in
  let string key =
    match field key with
    | `String s when not (String.contains s '\000') -> s
    | _ -> invalid (key ^ " deve essere una stringa senza NUL")
  in
  let number key =
    let value = match field key with
      | `Int n -> float_of_int n
      | `Float x -> x
      | _ -> invalid (key ^ " deve essere un numero")
    in
    if not (Float.is_finite value) then invalid (key ^ " deve essere finito");
    value
  in
  let program = string "program" in
  if program = "" then invalid "program vuoto";
  let args = match field "args" with
    | `List values -> List.map (function
        | `String s when not (String.contains s '\000') -> s
        | _ -> invalid "args deve contenere stringhe senza NUL") values
    | _ -> invalid "args deve essere un array"
  in
  let samples = match field "samples" with
    | `Int n when n > 0 -> n
    | _ -> invalid "samples deve essere un intero positivo"
  in
  let interval = number "interval_seconds" in
  let timeout = number "timeout_seconds" in
  if interval < 0. then invalid "interval_seconds deve essere non negativo";
  if timeout <= 0. then invalid "timeout_seconds deve essere positivo";
  let history_file = string "history_file" in
  if history_file = "" then invalid "history_file vuoto";
  { program; args; samples; interval; timeout; history_file }

let rec waitpid flags pid =
  try Unix.waitpid flags pid with
  | Unix.Unix_error (Unix.EINTR, _, _) -> waitpid flags pid

let select_read descriptors seconds =
  try let ready, _, _ = Unix.select descriptors [] [] seconds in ready with
  | Unix.Unix_error (Unix.EINTR, _, _) -> []

let sleep seconds =
  let start = monotonic () in
  let rec loop () =
    let remaining = seconds -. (monotonic () -. start) in
    if remaining > 0. then begin
      ignore (select_read [] (min remaining 3600.));
      loop ()
    end
  in
  loop ()

let kill pid =
  try Unix.kill pid Sys.sigkill with
  | Unix.Unix_error (Unix.ESRCH, _, _) -> ()

let run config =
  let started_at = Unix.gettimeofday () in
  let start = monotonic () in
  let descriptors = ref [] in
  let child = ref None in
  let close fd =
    descriptors := List.filter ((<>) fd) !descriptors;
    try Unix.close fd with Unix.Unix_error _ -> ()
  in
  let track fd = descriptors := fd :: !descriptors; fd in
  let pipe () =
    let r, w = Unix.pipe ~cloexec:true () in
    ignore (track r); ignore (track w); r, w
  in
  Fun.protect
    ~finally:(fun () ->
      Fun.protect
        ~finally:(fun () -> List.iter close !descriptors)
        (fun () -> match !child with
          | None -> ()
          | Some pid -> kill pid; ignore (waitpid [] pid)))
    (fun () ->
      let out_r, out_w = pipe () in
      let err_r, err_w = pipe () in
      Unix.set_nonblock out_r;
      Unix.set_nonblock err_r;
      let input = track (Unix.openfile "/dev/null" [Unix.O_RDONLY; Unix.O_CLOEXEC] 0) in
      let launched =
        try
          let argv = Array.of_list (config.program :: config.args) in
          Ok (Unix.create_process config.program argv input out_w err_w)
        with Unix.Unix_error (error, operation, argument) ->
          Error (Printf.sprintf "%s(%s): %s" operation argument
                   (Unix.error_message error))
      in
      match launched with
      | Error message ->
          { started_at; duration = monotonic () -. start;
            stdout = ""; stderr = ""; outcome = Launch_error message }
      | Ok pid ->
          child := Some pid;
          close input; close out_w; close err_w;
          let stdout = Buffer.create 4096 in
          let stderr = Buffer.create 4096 in
          let streams = ref [out_r, stdout; err_r, stderr] in
          let status = ref None in
          let finished = ref None in
          let timed_out = ref false in
          let scratch = Bytes.create 65536 in
          let read fd buffer =
            try
              let count = Unix.read fd scratch 0 (Bytes.length scratch) in
              if count = 0 then begin
                streams := List.filter (fun (other, _) -> other <> fd) !streams;
                close fd
              end else Buffer.add_subbytes buffer scratch 0 count
            with
            | Unix.Unix_error ((Unix.EAGAIN | Unix.EWOULDBLOCK | Unix.EINTR), _, _) -> ()
          in
          while !status = None || !streams <> [] do
            if !status = None then begin
              let waited, result = waitpid [Unix.WNOHANG] pid in
              if waited <> 0 then begin
                status := Some result;
                child := None;
                finished := Some (monotonic ())
              end else if not !timed_out && monotonic () -. start >= config.timeout then begin
                timed_out := true;
                kill pid
              end
            end;
            if !status = None || !streams <> [] then begin
              let delay =
                if !status <> None then 0.
                else if !timed_out then 0.01
                else min 0.05 (max 0. (config.timeout -. (monotonic () -. start)))
              in
              let ready = select_read (List.map fst !streams) delay in
              List.iter (fun (fd, buffer) ->
                if List.mem fd ready then read fd buffer) !streams
            end
          done;
          let outcome =
            if !timed_out then Timeout
            else match !status with
              | Some (Unix.WEXITED 0) -> Success
              | Some (Unix.WEXITED code) -> Exit_code code
              | Some (Unix.WSIGNALED signal) -> Signal signal
              | Some (Unix.WSTOPPED _) | None -> failwith "stato del processo inatteso"
          in
          let finish = match !finished with Some t -> t | None -> assert false in
          { started_at; duration = finish -. start;
            stdout = Buffer.contents stdout; stderr = Buffer.contents stderr; outcome })

let outcome_json = function
  | Success -> `Assoc ["kind", `String "success"; "exit_code", `Int 0]
  | Exit_code code -> `Assoc ["kind", `String "exit_code"; "exit_code", `Int code]
  | Signal signal -> `Assoc ["kind", `String "signal"; "ocaml_signal", `Int signal]
  | Timeout -> `Assoc ["kind", `String "timeout"]
  | Launch_error message -> `Assoc ["kind", `String "launch_error"; "message", `String message]

(* Una codifica reversibile mantiene validi i record JSON anche per output non UTF-8. *)
let base64 input =
  let alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/" in
  let output = Buffer.create (String.length input) in
  let emit n = Buffer.add_char output alphabet.[n] in
  let rec loop i =
    if i < String.length input then begin
      let a = Char.code input.[i] in
      let has_b = i + 1 < String.length input in
      let has_c = i + 2 < String.length input in
      let b = if has_b then Char.code input.[i + 1] else 0 in
      let c = if has_c then Char.code input.[i + 2] else 0 in
      emit (a lsr 2);
      emit (((a land 3) lsl 4) lor (b lsr 4));
      if has_b then emit (((b land 15) lsl 2) lor (c lsr 6))
      else Buffer.add_char output '=';
      if has_c then emit (c land 63) else Buffer.add_char output '=';
      loop (i + 3)
    end
  in
  loop 0; Buffer.contents output

let execute config =
  let history = open_out_gen
      [Open_wronly; Open_creat; Open_append; Open_binary] 0o600 config.history_file in
  Fun.protect ~finally:(fun () -> close_out history) (fun () ->
    let previous = ref None in
    let successes = ref 0 and failures = ref 0 and timeouts = ref 0 and changes = ref 0 in
    for index = 1 to config.samples do
      let sample = run config in
      let changed = match sample.outcome with
        | Success ->
            incr successes;
            let value = match !previous with
              | None -> `Null
              | Some output ->
                  let differs = output <> sample.stdout in
                  if differs then incr changes;
                  `Bool differs
            in
            previous := Some sample.stdout;
            value
        | Timeout -> incr timeouts; `Null
        | Launch_error _ | Exit_code _ | Signal _ -> incr failures; `Null
      in
      let record = `Assoc [
        "sample", `Int index;
        "started_at_unix_seconds", `Float sample.started_at;
        "duration_seconds", `Float sample.duration;
        "stream_encoding", `String "base64";
        "stdout", `String (base64 sample.stdout);
        "stderr", `String (base64 sample.stderr);
        "outcome", outcome_json sample.outcome;
        "changed", changed
      ] in
      output_string history (Yojson.Safe.to_string record);
      output_char history '\n';
      flush history;
      if index < config.samples then sleep config.interval
    done;
    let summary = `Assoc [
      "successes", `Int !successes;
      "failures", `Int !failures;
      "timeouts", `Int !timeouts;
      "changes", `Int !changes
    ] in
    print_endline (Yojson.Safe.to_string summary))

let () =
  if Array.length Sys.argv <> 2 then begin
    prerr_endline "Uso: command_sampler CONFIG.json";
    exit 2
  end;
  try execute (load_config Sys.argv.(1)) with
  | exception_value ->
      prerr_endline (Printexc.to_string exception_value);
      exit 1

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
  | Start_error of string

type result = {
  started_at : float;
  duration : float;
  stdout : string;
  stderr : string;
  outcome : outcome;
}

let invalid message = invalid_arg ("configurazione: " ^ message)

let load_config path =
  let fields = match Yojson.Basic.from_file path with
    | `Assoc fields -> fields
    | _ -> invalid "è richiesto un oggetto JSON"
  in
  let field name = match List.assoc_opt name fields with
    | Some value -> value
    | None -> invalid ("campo mancante: " ^ name)
  in
  let string name = match field name with
    | `String s when not (String.contains s '\000') -> s
    | _ -> invalid (name ^ " deve essere una stringa senza NUL")
  in
  let number name =
    let value = match field name with
      | `Int n -> float_of_int n
      | `Float n -> n
      | _ -> invalid (name ^ " deve essere un numero")
    in
    if not (Float.is_finite value) then invalid (name ^ " deve essere finito");
    value
  in
  let program = string "program" in
  if program = "" then invalid "program non può essere vuoto";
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
  if history_file = "" then invalid "history_file non può essere vuoto";
  { program; args; samples; interval; timeout; history_file }

let rec waitpid flags pid =
  try Unix.waitpid flags pid with
  | Unix.Unix_error (Unix.EINTR, _, _) -> waitpid flags pid

let select_read fds seconds =
  try let ready, _, _ = Unix.select fds [] [] seconds in ready with
  | Unix.Unix_error (Unix.EINTR, _, _) -> []

let sleep seconds =
  let deadline = Unix.gettimeofday () +. seconds in
  let rec loop () =
    let remaining = deadline -. Unix.gettimeofday () in
    if remaining > 0. then (
      ignore (select_read [] (min remaining 3600.));
      loop ())
  in
  loop ()

let execute config =
  let started_at = Unix.gettimeofday () in
  let owned = ref [] in
  let own fd = owned := fd :: !owned; fd in
  let close fd =
    if List.mem fd !owned then (
      owned := List.filter ((<>) fd) !owned;
      try Unix.close fd with Unix.Unix_error _ -> ())
  in
  let cleanup () = List.iter close !owned in
  let pipe () =
    let rd, wr = Unix.pipe ~cloexec:true () in
    ignore (own rd); ignore (own wr);
    rd, wr
  in
  let spawned =
    try
      let out_rd, out_wr = pipe () in
      let err_rd, err_wr = pipe () in
      let input = own (Unix.openfile "/dev/null" [Unix.O_RDONLY; Unix.O_CLOEXEC] 0) in
      Unix.set_nonblock out_rd;
      Unix.set_nonblock err_rd;
      let argv = Array.of_list (config.program :: config.args) in
      let pid = Unix.create_process config.program argv input out_wr err_wr in
      close input; close out_wr; close err_wr;
      Ok (pid, out_rd, err_rd)
    with exn ->
      cleanup ();
      Error (Printexc.to_string exn)
  in
  match spawned with
  | Error message ->
      { started_at; duration = max 0. (Unix.gettimeofday () -. started_at);
        stdout = ""; stderr = ""; outcome = Start_error message }
  | Ok (pid, out_rd, err_rd) ->
      let status = ref None in
      let timed_out = ref false in
      let stdout_buffer = Buffer.create 4096 in
      let stderr_buffer = Buffer.create 4096 in
      let streams = ref [out_rd, stdout_buffer; err_rd, stderr_buffer] in
      let bytes = Bytes.create 65536 in
      let kill () =
        try Unix.kill pid Sys.sigkill with
        | Unix.Unix_error (Unix.ESRCH, _, _) -> ()
      in
      let poll () =
        if !status = None then (
          let child, st = waitpid [Unix.WNOHANG] pid in
          if child <> 0 then status := Some st)
      in
      let read_once fd =
        let buffer = List.assoc fd !streams in
        try
          let count = Unix.read fd bytes 0 (Bytes.length bytes) in
          if count = 0 then (
            streams := List.filter (fun (other, _) -> other <> fd) !streams;
            close fd)
          else Buffer.add_subbytes buffer bytes 0 count
        with
        | Unix.Unix_error ((Unix.EAGAIN | Unix.EWOULDBLOCK | Unix.EINTR), _, _) -> ()
      in
      let run () =
        let deadline = started_at +. config.timeout in
        while !status = None || !streams <> [] do
          poll ();
          let now = Unix.gettimeofday () in
          if !status = None && now >= deadline then (
            timed_out := true;
            kill ();
            let _, st = waitpid [] pid in
            status := Some st);
          if !streams <> [] || !status = None then (
            let delay =
              if !status = None then min 0.05 (max 0. (deadline -. Unix.gettimeofday ()))
              else 0.05
            in
            let ready = select_read (List.map fst !streams) delay in
            List.iter read_once ready)
        done;
        let outcome =
          if !timed_out then Timeout
          else match !status with
            | Some (Unix.WEXITED 0) -> Success
            | Some (Unix.WEXITED code) -> Exit_code code
            | Some (Unix.WSIGNALED signal) -> Signal signal
            | Some (Unix.WSTOPPED signal) -> Signal signal
            | None -> failwith "stato del processo assente"
        in
        { started_at; duration = max 0. (Unix.gettimeofday () -. started_at);
          stdout = Buffer.contents stdout_buffer;
          stderr = Buffer.contents stderr_buffer; outcome }
      in
      match run () with
      | result -> cleanup (); result
      | exception exn ->
          if !status = None then (
            (try kill () with _ -> ());
            (try ignore (waitpid [] pid) with _ -> ()));
          cleanup ();
          raise exn

(* JSON strings are UTF-8. Encoding every captured byte as U+00XX keeps
   arbitrary command output reversible, including invalid UTF-8 and NUL. *)
let byte_string s =
  let buffer = Buffer.create (String.length s) in
  String.iter (fun ch ->
    let code = Char.code ch in
    if code < 128 then Buffer.add_char buffer ch
    else (
      Buffer.add_char buffer (Char.chr (0xc0 lor (code lsr 6)));
      Buffer.add_char buffer (Char.chr (0x80 lor (code land 0x3f))))) s;
  `String (Buffer.contents buffer)

let outcome_json = function
  | Success -> `Assoc ["kind", `String "success"; "exit_code", `Int 0]
  | Exit_code code -> `Assoc ["kind", `String "exit_code"; "exit_code", `Int code]
  | Signal signal -> `Assoc ["kind", `String "signal"; "signal", `Int signal]
  | Timeout -> `Assoc ["kind", `String "timeout"]
  | Start_error message -> `Assoc ["kind", `String "start_error"; "message", `String message]

let sample_json index result changed =
  `Assoc [
    "sample", `Int index;
    "started_at", `Float result.started_at;
    "duration_seconds", `Float result.duration;
    "stdout", byte_string result.stdout;
    "stderr", byte_string result.stderr;
    "output_encoding", `String "byte-to-U+00XX";
    "outcome", outcome_json result.outcome;
    "changed", (match changed with None -> `Null | Some value -> `Bool value)
  ]

let run config =
  let fd = Unix.openfile config.history_file
      [Unix.O_WRONLY; Unix.O_CREAT; Unix.O_APPEND; Unix.O_CLOEXEC] 0o600 in
  let history = Unix.out_channel_of_descr fd in
  Fun.protect ~finally:(fun () -> close_out_noerr history) (fun () ->
    let previous = ref None in
    let successes = ref 0 and failures = ref 0 and timeouts = ref 0 and changes = ref 0 in
    for index = 1 to config.samples do
      let result = execute config in
      let changed = match result.outcome with
        | Success ->
            incr successes;
            let changed = Option.map (fun old -> old <> result.stdout) !previous in
            previous := Some result.stdout;
            if changed = Some true then incr changes;
            changed
        | Timeout -> incr timeouts; None
        | Start_error _ | Exit_code _ | Signal _ -> incr failures; None
      in
      Yojson.Basic.to_channel history (sample_json index result changed);
      output_char history '\n';
      flush history;
      if index < config.samples then sleep config.interval
    done;
    Yojson.Basic.to_channel stdout (`Assoc [
      "successes", `Int !successes;
      "failures", `Int !failures;
      "timeouts", `Int !timeouts;
      "changes", `Int !changes
    ]);
    output_char stdout '\n';
    flush stdout)

let () =
  if Array.length Sys.argv <> 2 then (
    prerr_endline "Uso: command_sampler CONFIG.json";
    exit 2);
  try run (load_config Sys.argv.(1)) with exn ->
    prerr_endline ("command_sampler: " ^ Printexc.to_string exn);
    exit 1

open Unix

let fail message = raise (Invalid_argument message)

let member name json = Yojson.Basic.Util.member name json

let string_field name json =
  match member name json with
  | `String s -> s
  | _ -> fail (name ^ " must be a string")

let number_field name json =
  let value = match member name json with
    | `Int n -> float_of_int n
    | `Float f -> f
    | _ -> fail (name ^ " must be a number")
  in
  if not (Float.is_finite value) then fail (name ^ " must be finite");
  value

let close_noerr fd = try Unix.close fd with Unix_error _ -> ()

let rec wait_no_intr pid flags =
  try Unix.waitpid flags pid with
  | Unix_error (EINTR, _, _) -> wait_no_intr pid flags

let sleep seconds =
  let deadline = Unix.gettimeofday () +. seconds in
  let rec loop () =
    let remaining = deadline -. Unix.gettimeofday () in
    if remaining > 0. then
      try ignore (Unix.select [] [] [] remaining); loop ()
      with Unix_error (EINTR, _, _) -> loop ()
  in
  loop ()

let timestamp t =
  let tm = Unix.gmtime t in
  let milliseconds = int_of_float ((t -. floor t) *. 1000.) in
  Printf.sprintf "%04d-%02d-%02dT%02d:%02d:%02d.%03dZ"
    (tm.tm_year + 1900) (tm.tm_mon + 1) tm.tm_mday
    tm.tm_hour tm.tm_min tm.tm_sec milliseconds

type outcome = Success | Exit of int | Signal of int | Timeout | Start_error of string

type result = {
  started_at : float;
  duration : float;
  stdout : string;
  stderr : string;
  outcome : outcome;
}

let run program args timeout =
  let started_at = Unix.gettimeofday () in
  let finish outcome stdout stderr =
    { started_at; duration = max 0. (Unix.gettimeofday () -. started_at);
      stdout; stderr; outcome }
  in
  let descriptors = ref [] in
  let pipe () =
    let r, w = Unix.pipe ~cloexec:true () in
    descriptors := r :: w :: !descriptors;
    r, w
  in
  try
    let out_r, out_w = pipe () in
    let err_r, err_w = pipe () in
    let exec_r, exec_w = pipe () in
    match Unix.fork () with
    | 0 ->
        (try
           close_noerr out_r; close_noerr err_r; close_noerr exec_r;
           Unix.dup2 out_w Unix.stdout;
           Unix.dup2 err_w Unix.stderr;
           close_noerr out_w; close_noerr err_w;
           Unix.execv program (Array.of_list (program :: args))
         with exn ->
           let message = Printexc.to_string exn in
           (try
              let bytes = Bytes.of_string message in
              let rec write offset =
                if offset < Bytes.length bytes then
                  let n = Unix.write exec_w bytes offset (Bytes.length bytes - offset) in
                  if n > 0 then write (offset + n)
              in write 0
            with _ -> ());
           Unix._exit 127)
    | pid ->
        close_noerr out_w; close_noerr err_w; close_noerr exec_w;
        let streams = ref [out_r, Buffer.create 256; err_r, Buffer.create 256;
                           exec_r, Buffer.create 128] in
        let out_buffer = List.assoc out_r !streams in
        let err_buffer = List.assoc err_r !streams in
        let exec_buffer = List.assoc exec_r !streams in
        List.iter (fun (fd, _) -> Unix.set_nonblock fd) !streams;
        let status = ref None in
        let timed_out = ref false in
        let deadline = started_at +. timeout in
        let reap_nonblocking () =
          if !status = None then
            let found, state = wait_no_intr pid [WNOHANG] in
            if found <> 0 then status := Some state
        in
        let kill_and_reap () =
          if !status = None then begin
            (try Unix.kill pid Sys.sigkill with Unix_error (ESRCH, _, _) -> ());
            let _, state = wait_no_intr pid [] in
            status := Some state
          end
        in
        let read_ready fd buffer =
          let bytes = Bytes.create 65536 in
          try
            let n = Unix.read fd bytes 0 (Bytes.length bytes) in
            if n = 0 then begin
              close_noerr fd;
              streams := List.filter (fun (other, _) -> other <> fd) !streams
            end else Buffer.add_subbytes buffer bytes 0 n
          with Unix_error ((EAGAIN | EWOULDBLOCK | EINTR), _, _) -> ()
        in
        (try
           while !status = None || !streams <> [] do
             reap_nonblocking ();
             let now = Unix.gettimeofday () in
             if !status = None && now >= deadline then begin
               timed_out := true;
               kill_and_reap ()
             end;
             if !streams <> [] then begin
               let delay = if !status = None then min 0.1 (max 0. (deadline -. Unix.gettimeofday ())) else 0.1 in
               let ready =
                 try let r, _, _ = Unix.select (List.map fst !streams) [] [] delay in r
                 with Unix_error (EINTR, _, _) -> []
               in
               List.iter (fun fd ->
                 match List.assoc_opt fd !streams with
                 | Some buffer -> read_ready fd buffer
                 | None -> ()) ready
             end else if !status = None then sleep (min 0.05 (max 0. (deadline -. Unix.gettimeofday ())))
           done;
           let outcome =
             if !timed_out then Timeout
             else if Buffer.length exec_buffer > 0 then Start_error (Buffer.contents exec_buffer)
             else match !status with
               | Some (WEXITED 0) -> Success
               | Some (WEXITED code) -> Exit code
               | Some (WSIGNALED signal) | Some (WSTOPPED signal) -> Signal signal
               | None -> assert false
           in
           finish outcome (Buffer.contents out_buffer) (Buffer.contents err_buffer)
         with exn ->
           List.iter (fun (fd, _) -> close_noerr fd) !streams;
           kill_and_reap ();
           raise exn)
  with
  | Unix_error (error, operation, argument) ->
      List.iter close_noerr !descriptors;
      finish (Start_error (Printf.sprintf "%s(%s): %s" operation argument (Unix.error_message error))) "" ""

let outcome_json = function
  | Success -> `Assoc ["kind", `String "success"; "exit_code", `Int 0]
  | Exit code -> `Assoc ["kind", `String "exit_code"; "exit_code", `Int code]
  | Signal signal -> `Assoc ["kind", `String "signal"; "signal", `Int signal]
  | Timeout -> `Assoc ["kind", `String "timeout"]
  | Start_error message -> `Assoc ["kind", `String "start_error"; "message", `String message]

let main () =
  if Array.length Sys.argv <> 2 then fail "usage: command_sampler CONFIG.json";
  let config = Yojson.Basic.from_file Sys.argv.(1) in
  let program = string_field "program" config in
  let args = match member "args" config with
    | `List values -> List.map (function `String s -> s | _ -> fail "args must contain strings") values
    | _ -> fail "args must be an array"
  in
  let samples = match member "samples" config with
    | `Int n when n > 0 -> n
    | _ -> fail "samples must be a positive integer"
  in
  let interval = number_field "interval_seconds" config in
  let timeout = number_field "timeout_seconds" config in
  if interval < 0. then fail "interval_seconds must be nonnegative";
  if timeout <= 0. then fail "timeout_seconds must be positive";
  let history_file = string_field "history_file" config in
  let history = open_out_gen [Open_wronly; Open_creat; Open_append; Open_binary] 0o666 history_file in
  Fun.protect ~finally:(fun () -> close_out_noerr history) (fun () ->
    let last_success = ref None in
    let successes = ref 0 and failures = ref 0 and timeouts = ref 0 and changes = ref 0 in
    for index = 1 to samples do
      let result = run program args timeout in
      let changed = match result.outcome with
        | Success ->
            incr successes;
            let changed = match !last_success with
              | None -> `Null
              | Some previous ->
                  let differs = previous <> result.stdout in
                  if differs then incr changes;
                  `Bool differs
            in
            last_success := Some result.stdout;
            changed
        | Timeout -> incr timeouts; `Null
        | _ -> incr failures; `Null
      in
      let record = `Assoc [
        "started_at", `String (timestamp result.started_at);
        "duration_seconds", `Float result.duration;
        "stdout", `String result.stdout;
        "stderr", `String result.stderr;
        "outcome", outcome_json result.outcome;
        "changed", changed
      ] in
      Yojson.Basic.to_channel history record;
      output_char history '\n';
      flush history;
      if index < samples then sleep interval
    done;
    let summary = `Assoc ["successes", `Int !successes; "failures", `Int !failures;
                          "timeouts", `Int !timeouts; "changes", `Int !changes] in
    Yojson.Basic.to_channel stdout summary;
    output_char stdout '\n';
    flush stdout)

let () =
  try main () with exn ->
    prerr_endline (Printexc.to_string exn);
    exit 1

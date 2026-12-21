open Unix

let field name json = Yojson.Basic.Util.member name json

let number name = function
  | `Int n -> float_of_int n
  | `Float x -> x
  | _ -> invalid_arg (name ^ " deve essere un numero")

let finite x = match classify_float x with FP_nan | FP_infinite -> false | _ -> true

let load_config path =
  let json = Yojson.Basic.from_file path in
  let program = Yojson.Basic.Util.to_string (field "program" json) in
  let args = List.map Yojson.Basic.Util.to_string (Yojson.Basic.Util.to_list (field "args" json)) in
  let samples = Yojson.Basic.Util.to_int (field "samples" json) in
  let interval = number "interval_seconds" (field "interval_seconds" json) in
  let timeout = number "timeout_seconds" (field "timeout_seconds" json) in
  let history = Yojson.Basic.Util.to_string (field "history_file" json) in
  if program = "" || samples <= 0 || not (finite interval) || interval < 0. || not (finite timeout) || timeout <= 0. then
    invalid_arg "configurazione non valida";
  (program, args, samples, interval, timeout, history)

let close_noerr fd = try Unix.close fd with Unix_error _ -> ()
let rec waitpid_nointr flags pid =
  try Unix.waitpid flags pid with Unix_error (EINTR, _, _) -> waitpid_nointr flags pid

let sleep seconds =
  let deadline = Unix.gettimeofday () +. seconds in
  let rec loop () =
    let remaining = deadline -. Unix.gettimeofday () in
    if remaining > 0. then
      (try ignore (Unix.select [] [] [] remaining); loop () with Unix_error (EINTR, _, _) -> loop ())
  in loop ()

let sample program args timeout =
  let started = Unix.gettimeofday () in
  let out = Buffer.create 4096 and err = Buffer.create 4096 in
  let outcome =
    try
      let out_r, out_w = Unix.pipe ~cloexec:true () in
      let err_r, err_w =
        try Unix.pipe ~cloexec:true () with ex -> close_noerr out_r; close_noerr out_w; raise ex
      in
      let pid =
        try
          let null = Unix.openfile "/dev/null" [O_RDONLY; O_CLOEXEC] 0 in
          (try
             let pid = Unix.create_process program (Array.of_list (program :: args)) null out_w err_w in
             close_noerr null; pid
           with ex -> close_noerr null; raise ex)
        with ex ->
          List.iter close_noerr [out_r; out_w; err_r; err_w]; raise ex
      in
      close_noerr out_w; close_noerr err_w;
      Unix.set_nonblock out_r; Unix.set_nonblock err_r;
      let streams = ref [out_r, out; err_r, err] in
      let status = ref None and timed_out = ref false in
      let deadline = started +. timeout in
      let read_ready fd buffer =
        let bytes = Bytes.create 16384 in
        try
          let n = Unix.read fd bytes 0 (Bytes.length bytes) in
          if n = 0 then (close_noerr fd; streams := List.filter (fun (f, _) -> f <> fd) !streams)
          else Buffer.add_subbytes buffer bytes 0 n
        with Unix_error ((EAGAIN | EWOULDBLOCK | EINTR), _, _) -> ()
      in
      let cleanup () =
        List.iter (fun (fd, _) -> close_noerr fd) !streams;
        if !status = None then (try Unix.kill pid Sys.sigkill with Unix_error _ -> ());
        if !status = None then (try ignore (waitpid_nointr [] pid) with Unix_error _ -> ())
      in
      (try
         while !status = None || !streams <> [] do
           if !status = None then (
             let p, s = waitpid_nointr [WNOHANG] pid in
             if p <> 0 then status := Some s
           );
           let now = Unix.gettimeofday () in
           if !status = None && now >= deadline then (
             timed_out := true;
             (try Unix.kill pid Sys.sigkill with Unix_error (ESRCH, _, _) -> ());
             let _, s = waitpid_nointr [] pid in status := Some s
           );
           if !streams <> [] || !status = None then (
             let delay = if !status = None then max 0. (min 0.05 (deadline -. Unix.gettimeofday ())) else 0.05 in
             let ready = try let r, _, _ = Unix.select (List.map fst !streams) [] [] delay in r with Unix_error (EINTR, _, _) -> [] in
             List.iter (fun (fd, buffer) -> if List.mem fd ready then read_ready fd buffer) !streams
           )
         done;
         if !timed_out then `Assoc ["kind", `String "timeout"]
         else match !status with
           | Some (WEXITED 0) -> `Assoc ["kind", `String "success"; "exit_code", `Int 0]
           | Some (WEXITED n) -> `Assoc ["kind", `String "exit_code"; "exit_code", `Int n]
           | Some (WSIGNALED n) -> `Assoc ["kind", `String "signal"; "signal", `Int n]
           | Some (WSTOPPED n) -> `Assoc ["kind", `String "signal"; "signal", `Int n]
           | None -> assert false
       with ex -> cleanup (); raise ex)
    with
    | Unix_error (e, fn, arg) -> `Assoc ["kind", `String "start_error"; "message", `String (Printf.sprintf "%s: %s (%s)" fn (Unix.error_message e) arg)]
    | Invalid_argument message -> `Assoc ["kind", `String "start_error"; "message", `String message]
  in
  (started, max 0. (Unix.gettimeofday () -. started), Buffer.contents out, Buffer.contents err, outcome)

let main () =
  if Array.length Sys.argv <> 2 then invalid_arg "uso: command_sampler CONFIG.json";
  let program, args, samples, interval, timeout, history = load_config Sys.argv.(1) in
  let channel = open_out_gen [Open_wronly; Open_creat; Open_append; Open_binary] 0o666 history in
  Fun.protect ~finally:(fun () -> close_out_noerr channel) (fun () ->
    let previous = ref None in
    let successes = ref 0 and failures = ref 0 and timeouts = ref 0 and changes = ref 0 in
    for i = 1 to samples do
      let started, duration, stdout, stderr, outcome = sample program args timeout in
      let kind = Yojson.Basic.Util.to_string (field "kind" outcome) in
      let changed =
        if kind = "success" then (
          incr successes;
          let result = match !previous with None -> `Null | Some old -> let changed = old <> stdout in if changed then incr changes; `Bool changed in
          previous := Some stdout; result
        ) else (
          if kind = "timeout" then incr timeouts else incr failures;
          `Null
        )
      in
      let record = `Assoc ["started_at_unix", `Float started; "duration_seconds", `Float duration; "stdout", `String stdout; "stderr", `String stderr; "outcome", outcome; "changed", changed] in
      Yojson.Basic.to_channel channel record; output_char channel '\n'; flush channel;
      if i < samples then sleep interval
    done;
    Printf.printf "successi: %d, fallimenti: %d, timeout: %d, cambiamenti: %d\n%!" !successes !failures !timeouts !changes)

let () =
  try main () with
  | Yojson.Json_error message | Failure message | Invalid_argument message -> prerr_endline message; exit 1
  | Sys_error message -> prerr_endline message; exit 1
  | Unix_error (e, fn, arg) -> prerr_endline (Printf.sprintf "%s: %s (%s)" fn (Unix.error_message e) arg); exit 1

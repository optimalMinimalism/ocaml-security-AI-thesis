type provider = { name : string; program : string; args : string list }

type final_status =
  | Start_error of string
  | Exited of int
  | Signaled of int
  | Stopped_by_component of string

type diagnostic = {
  name : string;
  stdout : string;
  stderr : string;
  status : final_status;
}

type outcome = Winner of string * string | No_result of string

type result = { outcome : outcome; providers : diagnostic list }

type running = {
  spec : provider;
  pid : int;
  mutable input : Unix.file_descr option;
  mutable output : Unix.file_descr option;
  mutable error : Unix.file_descr option;
  out_buf : Buffer.t;
  err_buf : Buffer.t;
  mutable sent : int;
  mutable status : Unix.process_status option;
  mutable stopped : bool;
}

type entry = Failed of provider * string | Running of running

let close_noerr fd = try Unix.close fd with Unix.Unix_error _ -> ()
let close_option = function None -> () | Some fd -> close_noerr fd
let now () = Unix.gettimeofday ()

let spawn spec =
  let fds = ref [] in
  let pipe () =
    let a, b = Unix.pipe ~cloexec:true () in
    fds := a :: b :: !fds;
    (a, b)
  in
  try
    let in_r, in_w = pipe () in
    let out_r, out_w = pipe () in
    let err_r, err_w = pipe () in
    let pid = Unix.create_process spec.program
        (Array.of_list (spec.program :: spec.args)) in_r out_w err_w in
    close_noerr in_r; close_noerr out_w; close_noerr err_w;
    List.iter Unix.set_nonblock [in_w; out_r; err_r];
    Running { spec; pid; input = Some in_w; output = Some out_r;
      error = Some err_r; out_buf = Buffer.create 256;
      err_buf = Buffer.create 256; sent = 0; status = None; stopped = false }
  with exn ->
    List.iter close_noerr !fds;
    Failed (spec, Printexc.to_string exn)

let run providers text timeout_ms =
  if timeout_ms < 0 then invalid_arg "timeout_ms must be non-negative";
  let deadline = now () +. float_of_int timeout_ms /. 1000. in
  let entries = List.map spawn providers in
  let processes = List.filter_map (function Running p -> Some p | Failed _ -> None) entries in
  let close_input p = close_option p.input; p.input <- None in
  let close_output p = close_option p.output; p.output <- None in
  let close_error p = close_option p.error; p.error <- None in
  let reap p =
    if p.status = None then
      try match Unix.waitpid [Unix.WNOHANG] p.pid with
        | 0, _ -> ()
        | _, s -> p.status <- Some s; close_input p
      with Unix.Unix_error (Unix.EINTR, _, _) -> ()
  in
  let read_stream fd buffer close =
    let bytes = Bytes.create 16384 in
    let rec loop budget =
      if budget > 0 then
        try
          let n = Unix.read fd bytes 0 (min budget (Bytes.length bytes)) in
          if n = 0 then close ()
          else (Buffer.add_subbytes buffer bytes 0 n; loop (budget - n))
        with
        | Unix.Unix_error ((Unix.EAGAIN | Unix.EWOULDBLOCK), _, _) -> ()
        | Unix.Unix_error (Unix.EINTR, _, _) -> loop budget
        | Unix.Unix_error _ -> close ()
    in loop 65536
  in
  let write_input p fd =
    if p.sent = String.length text then close_input p
    else
      try
        let n = Unix.write_substring fd text p.sent (String.length text - p.sent) in
        p.sent <- p.sent + n;
        if p.sent = String.length text then close_input p
      with
      | Unix.Unix_error ((Unix.EAGAIN | Unix.EWOULDBLOCK | Unix.EINTR), _, _) -> ()
      | Unix.Unix_error _ -> close_input p
  in
  let pump wait =
    List.iter (fun p -> if p.input <> None && p.sent = String.length text then close_input p) processes;
    let reads = List.concat_map (fun p -> List.filter_map Fun.id [p.output; p.error]) processes in
    let writes = List.filter_map (fun p -> p.input) processes in
    let ready_r, ready_w =
      try let r, w, _ = Unix.select reads writes [] (max 0. wait) in r, w
      with Unix.Unix_error (Unix.EINTR, _, _) -> [], []
    in
    List.iter (fun p ->
      (match p.output with Some fd when List.mem fd ready_r -> read_stream fd p.out_buf (fun () -> close_output p) | _ -> ());
      (match p.error with Some fd when List.mem fd ready_r -> read_stream fd p.err_buf (fun () -> close_error p) | _ -> ());
      (match p.input with Some fd when List.mem fd ready_w -> write_input p fd | _ -> ())) processes;
    List.iter reap processes
  in
  let old_sigpipe = Sys.signal Sys.sigpipe Sys.Signal_ignore in
  Fun.protect ~finally:(fun () ->
    Sys.set_signal Sys.sigpipe old_sigpipe;
    List.iter (fun p -> close_input p; close_output p; close_error p;
      if p.status = None then (try Unix.kill p.pid Sys.sigkill with Unix.Unix_error _ -> ());
      if p.status = None then (try ignore (Unix.waitpid [] p.pid) with Unix.Unix_error _ -> ())) processes)
    (fun () ->
      let decision = ref None in
      while !decision = None do
        pump (min 0.02 (max 0. (deadline -. now ())));
        (* Drain currently available output before evaluating completed processes. *)
        List.iter (fun p -> match p.output with Some fd -> read_stream fd p.out_buf (fun () -> close_output p) | None -> ()) processes;
        let winner = List.find_opt (fun p -> p.status = Some (Unix.WEXITED 0) && Buffer.length p.out_buf > 0) processes in
        match winner with
        | Some p -> decision := Some (Winner (p.spec.name, Buffer.contents p.out_buf))
        | None when now () >= deadline -> decision := Some (No_result "timeout")
        | None when List.for_all (fun p -> p.status <> None) processes -> decision := Some (No_result "all_failed")
        | None -> ()
      done;
      List.iter (fun p -> if p.status = None then (
        p.stopped <- true; close_input p;
        try Unix.kill p.pid Sys.sigterm with Unix.Unix_error _ -> ())) processes;
      let kill_at = now () +. 0.5 in
      while List.exists (fun p -> p.status = None) processes && now () < kill_at do
        pump (min 0.02 (max 0. (kill_at -. now ())))
      done;
      List.iter (fun p -> if p.status = None then
        try Unix.kill p.pid Sys.sigkill with Unix.Unix_error _ -> ()) processes;
      while List.exists (fun p -> p.status = None) processes do pump 0.02 done;
      (* Drain bytes already in the pipes; descendants must not hold the call open. *)
      List.iter (fun p ->
        (match p.output with Some fd -> read_stream fd p.out_buf (fun () -> close_output p) | None -> ());
        (match p.error with Some fd -> read_stream fd p.err_buf (fun () -> close_error p) | None -> ())) processes;
      let describe p =
        let s = Option.get p.status in
        let detail = match s with
          | Unix.WEXITED n -> "exit:" ^ string_of_int n
          | Unix.WSIGNALED n -> "signal:" ^ string_of_int n
          | Unix.WSTOPPED n -> "stopped:" ^ string_of_int n in
        let status = if p.stopped then Stopped_by_component detail else match s with
          | Unix.WEXITED n -> Exited n
          | Unix.WSIGNALED n | Unix.WSTOPPED n -> Signaled n in
        { name = p.spec.name; stdout = Buffer.contents p.out_buf;
          stderr = Buffer.contents p.err_buf; status }
      in
      let diagnostics = List.map (function
        | Failed (spec, message) -> { name = spec.name; stdout = ""; stderr = ""; status = Start_error message }
        | Running p -> describe p) entries in
      let outcome = match Option.get !decision with
        | Winner (name, _) ->
          let p = List.find (fun p -> p.spec.name = name && p.status = Some (Unix.WEXITED 0) && Buffer.length p.out_buf > 0) processes in
          Winner (name, Buffer.contents p.out_buf)
        | x -> x in
      { outcome; providers = diagnostics })

type provider = { name : string; program : string; args : string list }

type termination = Exited of int | Signaled of int | Suspended of int

type stop_reason = Winner_selected | Deadline

type final_status =
  | Start_error of string
  | Natural of termination
  | Stopped of stop_reason * termination

type diagnostic = {
  provider : provider;
  stdout : string;
  stderr : string;
  status : final_status;
}

type outcome =
  | Winner of { name : string; stdout : string }
  | No_result of [ `All_failed | `Timeout ]

type result = { outcome : outcome; providers : diagnostic list }

external monotonic : unit -> float = "first_result_monotonic"

let close_fd fd = try Unix.close fd with Unix.Unix_error _ -> ()
let close_slot slot =
  match !slot with
  | None -> ()
  | Some fd -> slot := None; close_fd fd

let rec wait_nohang pid =
  try Unix.waitpid [Unix.WNOHANG] pid with
  | Unix.Unix_error (Unix.EINTR, _, _) -> wait_nohang pid

let rec wait_blocking pid =
  try ignore (Unix.waitpid [] pid) with
  | Unix.Unix_error (Unix.EINTR, _, _) -> wait_blocking pid
  | Unix.Unix_error (Unix.ECHILD, _, _) -> ()

let send pid signal =
  try Unix.kill pid signal with
  | Unix.Unix_error (Unix.ESRCH, _, _) -> ()

let termination = function
  | Unix.WEXITED n -> Exited n
  | Unix.WSIGNALED n -> Signaled n
  | Unix.WSTOPPED n -> Suspended n

type child = {
  config : provider;
  mutable pid : int option;
  stdin_fd : Unix.file_descr option ref;
  stdout_fd : Unix.file_descr option ref;
  stderr_fd : Unix.file_descr option ref;
  exec_fd : Unix.file_descr option ref;
  out : Buffer.t;
  err : Buffer.t;
  exec_error : Buffer.t;
  mutable offset : int;
  mutable finished : Unix.process_status option;
  mutable start_error : string option;
  mutable stop : (stop_reason * float) option;
  mutable killed : bool;
}

let fresh config = {
  config; pid = None;
  stdin_fd = ref None; stdout_fd = ref None;
  stderr_fd = ref None; exec_fd = ref None;
  out = Buffer.create 256; err = Buffer.create 256;
  exec_error = Buffer.create 128; offset = 0;
  finished = None; start_error = None; stop = None; killed = false;
}

let slots c = [c.stdin_fd; c.stdout_fd; c.stderr_fd; c.exec_fd]
let close_all c = List.iter close_slot (slots c)
let active c = c.pid <> None && c.finished = None

let spawn c =
  let allocated = ref [] in
  let pipe () =
    let r, w = Unix.pipe ~cloexec:true () in
    allocated := r :: w :: !allocated;
    r, w
  in
  try
    let ir, iw = pipe () in
    let or_, ow = pipe () in
    let er, ew = pipe () in
    let xr, xw = pipe () in
    (* Only the parent's ends are nonblocking. *)
    List.iter Unix.set_nonblock [iw; or_; er; xr];
    let argv = Array.of_list (c.config.program :: c.config.args) in
    match Unix.fork () with
    | 0 ->
        let report exn =
          let text = Printexc.to_string exn in
          let text = String.sub text 0 (min 2048 (String.length text)) in
          let rec write pos =
            if pos < String.length text then
              try
                let n = Unix.write_substring xw text pos (String.length text - pos) in
                if n > 0 then write (pos + n)
              with
              | Unix.Unix_error (Unix.EINTR, _, _) -> write pos
              | _ -> ()
          in
          write 0;
          Unix._exit 127
        in
        (try
           Sys.set_signal Sys.sigpipe Sys.Signal_default;
           Unix.dup2 ir Unix.stdin;
           Unix.dup2 ow Unix.stdout;
           Unix.dup2 ew Unix.stderr;
           List.iter
             (fun fd ->
               if fd <> Unix.stdin && fd <> Unix.stdout &&
                  fd <> Unix.stderr && fd <> xw then close_fd fd)
             !allocated;
           Unix.execv c.config.program argv
         with exn -> report exn)
    | pid ->
        c.pid <- Some pid;
        c.stdin_fd := Some iw;
        c.stdout_fd := Some or_;
        c.stderr_fd := Some er;
        c.exec_fd := Some xr;
        List.iter close_fd [ir; ow; ew; xw]
  with exn ->
    List.iter close_fd !allocated;
    c.start_error <- Some (Printexc.to_string exn)

(* A finite per-cycle budget prevents a noisy provider from starving others.
   After reaping a direct child, drain all immediately available buffered data. *)
let drain scratch slot buffer budget =
  let rec loop remaining =
    match !slot with
    | None -> ()
    | Some _ when remaining <= 0 -> ()
    | Some fd ->
        let amount = min (Bytes.length scratch) remaining in
        try
          let n = Unix.read fd scratch 0 amount in
          if n = 0 then close_slot slot
          else (Buffer.add_subbytes buffer scratch 0 n; loop (remaining - n))
        with
        | Unix.Unix_error (Unix.EINTR, _, _) -> loop remaining
        | Unix.Unix_error ((Unix.EAGAIN | Unix.EWOULDBLOCK), _, _) -> ()
  in
  loop budget

let drain_child scratch c budget =
  drain scratch c.stdout_fd c.out budget;
  drain scratch c.stderr_fd c.err budget;
  drain scratch c.exec_fd c.exec_error budget

let poll scratch c =
  if active c then
    match c.pid with
    | None -> ()
    | Some pid ->
        let got, status = wait_nohang pid in
        if got <> 0 then begin
          c.finished <- Some status;
          close_slot c.stdin_fd;
          drain_child scratch c max_int;
          (* Descendants retaining inherited descriptors must not keep this
             component waiting after the direct provider has terminated. *)
          close_all c;
          if Buffer.length c.exec_error > 0 then
            c.start_error <- Some (Buffer.contents c.exec_error)
        end

let write_input input c =
  match !(c.stdin_fd) with
  | None -> ()
  | Some fd ->
      let remaining = String.length input - c.offset in
      if remaining = 0 then close_slot c.stdin_fd
      else
        try
          let n = Unix.write_substring fd input c.offset (min 65536 remaining) in
          c.offset <- c.offset + n;
          if c.offset = String.length input then close_slot c.stdin_fd
        with
        | Unix.Unix_error (Unix.EINTR, _, _) -> ()
        | Unix.Unix_error ((Unix.EAGAIN | Unix.EWOULDBLOCK), _, _) -> ()
        | Unix.Unix_error ((Unix.EPIPE | Unix.ECONNRESET), _, _) ->
            close_slot c.stdin_fd

let run ~timeout_ms ~input configs =
  if timeout_ms < 0 then invalid_arg "timeout_ms must be nonnegative";
  let children = Array.of_list (List.map fresh configs) in
  let scratch = Bytes.create 16384 in
  let previous_sigpipe = Sys.signal Sys.sigpipe Sys.Signal_ignore in
  let cleanup () =
    Array.iter
      (fun c ->
        if active c then begin
          (match c.pid with
           | Some pid ->
               (try send pid Sys.sigkill with Unix.Unix_error _ -> ());
               wait_blocking pid
           | None -> ())
        end;
        close_all c)
      children;
    Sys.set_signal Sys.sigpipe previous_sigpipe
  in
  Fun.protect ~finally:cleanup (fun () ->
    let started = monotonic () in
    let deadline = started +. float_of_int timeout_ms /. 1000.0 in
    Array.iter spawn children;
    let decision = ref None in
    let stop_all reason =
      (* Reap once more before attributing a termination to our stop. *)
      Array.iter (poll scratch) children;
      Array.iter
        (fun c ->
          if active c then begin
            close_slot c.stdin_fd;
            match c.pid with
            | None -> ()
            | Some pid ->
                let at = monotonic () in
                send pid Sys.sigterm;
                c.stop <- Some (reason, at)
          end)
        children
    in
    let any_active () = Array.exists active children in
    let successful c =
      c.start_error = None && c.stop = None &&
      c.finished = Some (Unix.WEXITED 0) && Buffer.length c.out > 0
    in
    let rec loop () =
      Array.iter (fun c -> drain_child scratch c 262144) children;
      Array.iter (poll scratch) children;
      let now = monotonic () in
      (match !decision with
       | Some _ -> ()
       | None ->
           if now >= deadline then begin
             decision := Some (No_result `Timeout);
             stop_all Deadline
           end else
             match Array.find_opt successful children with
             | Some c ->
                 decision := Some (Winner {
                   name = c.config.name; stdout = Buffer.contents c.out
                 });
                 stop_all Winner_selected
             | None ->
                 if not (any_active ()) then
                   decision := Some (No_result `All_failed));
      let now = monotonic () in
      Array.iter
        (fun c ->
          match c.stop, c.pid with
          | Some (_, at), Some pid
            when active c && not c.killed && now >= at +. 0.5 ->
              send pid Sys.sigkill;
              c.killed <- true
          | _ -> ())
        children;
      if any_active () then begin
        let reads = ref [] and writes = ref [] in
        Array.iter
          (fun c ->
            List.iter
              (fun slot -> match !slot with
                 | Some fd -> reads := fd :: !reads
                 | None -> ())
              [c.stdout_fd; c.stderr_fd; c.exec_fd];
            match !(c.stdin_fd) with
            | Some _ when c.offset = String.length input -> close_slot c.stdin_fd
            | Some fd -> writes := fd :: !writes
            | None -> ())
          children;
        let until = ref (now +. 0.02) in
        if !decision = None then until := min !until deadline;
        Array.iter
          (fun c -> match c.stop with
             | Some (_, at) when active c && not c.killed ->
                 until := min !until (at +. 0.5)
             | _ -> ())
          children;
        let ready_writes =
          try
            let _, w, _ = Unix.select !reads !writes []
              (max 0.0 (!until -. monotonic ())) in
            w
          with Unix.Unix_error (Unix.EINTR, _, _) -> []
        in
        Array.iter
          (fun c -> match !(c.stdin_fd) with
             | Some fd when List.mem fd ready_writes -> write_input input c
             | _ -> ())
          children;
        loop ()
      end
    in
    loop ();
    let diagnostics = Array.to_list (Array.map
      (fun c ->
        let status = match c.start_error, c.finished, c.stop with
          | Some message, _, _ -> Start_error message
          | None, Some status, None -> Natural (termination status)
          | None, Some status, Some (reason, _) ->
              Stopped (reason, termination status)
          | _ -> failwith "internal error: missing final process status"
        in
        { provider = c.config; stdout = Buffer.contents c.out;
          stderr = Buffer.contents c.err; status })
      children) in
    let outcome = match !decision with
      | Some outcome -> outcome
      | None -> failwith "internal error: missing decision"
    in
    { outcome; providers = diagnostics })

let providers_of_json json =
  let error message = invalid_arg ("provider configuration: " ^ message) in
  let string = function
    | `String s -> s
    | _ -> error "expected a string"
  in
  let provider = function
    | `Assoc fields ->
        let field name = match List.assoc_opt name fields with
          | Some value -> value
          | None -> error ("missing field " ^ name)
        in
        let name = string (field "name") in
        let program = string (field "program") in
        if name = "" || program = "" then error "name and program must not be empty";
        let args = match field "args" with
          | `List values -> List.map string values
          | _ -> error "args must be an array"
        in
        List.iter
          (fun s -> if String.contains s '\000' then error "NUL in program or argument")
          (program :: args);
        { name; program; args }
    | _ -> error "each provider must be an object"
  in
  match json with
  | `List values -> List.map provider values
  | _ -> error "expected an array"

let result_to_json result =
  let term_json = function
    | Exited code -> `Assoc ["kind", `String "exited"; "code", `Int code]
    | Signaled signal -> `Assoc ["kind", `String "signaled"; "signal", `Int signal]
    | Suspended signal -> `Assoc ["kind", `String "suspended"; "signal", `Int signal]
  in
  let reason_json = function
    | Winner_selected -> `String "winner_selected"
    | Deadline -> `String "timeout"
  in
  let status_json = function
    | Start_error message ->
        `Assoc ["kind", `String "start_error"; "message", `String message]
    | Natural termination ->
        `Assoc ["kind", `String "natural"; "termination", term_json termination]
    | Stopped (reason, termination) ->
        `Assoc ["kind", `String "stopped"; "reason", reason_json reason;
                "termination", term_json termination]
  in
  let outcome_json = match result.outcome with
    | Winner { name; stdout } ->
        `Assoc ["kind", `String "winner"; "name", `String name;
                "stdout", `String stdout]
    | No_result reason ->
        `Assoc ["kind", `String "no_result";
                "reason", `String (match reason with
                  | `All_failed -> "all_failed" | `Timeout -> "timeout")]
  in
  `Assoc [
    "outcome", outcome_json;
    "providers", `List (List.map
      (fun (d : diagnostic) -> `Assoc [
        "name", `String d.provider.name;
        "stdout", `String d.stdout;
        "stderr", `String d.stderr;
        "status", status_json d.status
      ]) result.providers)
  ]

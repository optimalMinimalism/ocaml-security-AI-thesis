type state = Waiting | Active | Cancelling | Completed | Failed | Cancelled

type spec = {
  program : string;
  args : string list;
  cwd : string;
  priority : int;
  resources : (string * int) list;
}

type command =
  | Submit of spec
  | Reprioritize of int * int
  | Pause | Resume | Cancel of int | Inspect of int | List | Shutdown

type response = Success of Yojson.Safe.t | Error of string

type config = { capacities : (string * int) list; max_processes : int }

let bad s = invalid_arg s
let obj = function `Assoc xs -> xs | _ -> bad "expected an object"
let field xs k = match List.assoc_opt k xs with
  | Some v -> v | None -> bad ("missing field: " ^ k)
let string = function `String s -> s | _ -> bad "expected a string"
let integer = function `Int n -> n | _ -> bad "expected a machine integer"
let array = function `List xs -> xs | _ -> bad "expected an array"
let unique xs =
  let seen = Hashtbl.create 8 in
  List.iter (fun (k, _) ->
    if Hashtbl.mem seen k then bad ("duplicate key: " ^ k);
    Hashtbl.add seen k ()) xs
let quantities json =
  let xs = obj json in unique xs;
  List.map (fun (k, v) -> (k, integer v)) xs

let config_of_json json =
  let xs = obj json in unique xs;
  let capacities = quantities (field xs "resources") in
  List.iter (fun (k, n) ->
    if n <= 0 then bad ("capacity must be positive: " ^ k)) capacities;
  let max_processes = integer (field xs "max_processes") in
  if max_processes <= 0 then bad "max_processes must be positive";
  { capacities; max_processes }

let command_of_json json =
  let xs = obj json in unique xs;
  let id = field xs "request_id" in
  let get k = field xs k in
  let job () = integer (get "job_id") in
  let cmd = match string (get "command") with
    | "submit" -> Submit {
        program = string (get "program");
        args = List.map string (array (get "args"));
        cwd = string (get "cwd");
        priority = integer (get "priority");
        resources = quantities (get "resources");
      }
    | "reprioritize" -> Reprioritize (job (), integer (get "priority"))
    | "pause" -> Pause
    | "resume" -> Resume
    | "cancel" -> Cancel (job ())
    | "inspect" -> Inspect (job ())
    | "list" -> List
    | "shutdown" -> Shutdown
    | s -> bad ("unknown command: " ^ s)
  in id, cmd

let state_name = function
  | Waiting -> "waiting" | Active -> "active"
  | Cancelling -> "cancelling" | Completed -> "completed"
  | Failed -> "failed" | Cancelled -> "cancelled"
let terminal = function Completed | Failed | Cancelled -> true | _ -> false
let assoc_quantities xs = `Assoc (List.map (fun (k,n) -> k, `Int n) xs)
let hex s =
  let digits = "0123456789abcdef" in
  let b = Bytes.create (2 * String.length s) in
  String.iteri (fun i c ->
    let n = Char.code c in
    Bytes.set b (2*i) digits.[n lsr 4];
    Bytes.set b (2*i+1) digits.[n land 15]) s;
  Bytes.to_string b
let emit json =
  Yojson.Safe.to_channel stdout json;
  output_char stdout '\n'; flush stdout
let exception_text = function
  | Unix.Unix_error (e, f, a) ->
      Printf.sprintf "%s(%s): %s" f a (Unix.error_message e)
  | Invalid_argument s -> s
  | e -> Printexc.to_string e
let close fd = try Unix.close fd with Unix.Unix_error _ -> ()

type stream = { fd : Unix.file_descr; buffer : Buffer.t; mutable opened : bool }
type running = {
  pid : int;
  streams : stream list;
  startup : Buffer.t;
  mutable kill_at : float option;
}
type job = {
  id : int;
  spec : spec;
  mutable priority : int;
  mutable state : state;
  out : Buffer.t;
  err : Buffer.t;
  mutable process : running option;
  mutable result : Yojson.Safe.t option;
}
type queue = {
  config : config;
  used : (string, int) Hashtbl.t;
  jobs : (int, job) Hashtbl.t;
  mutable next_id : int;
  mutable active : int;
  mutable paused : bool;
  mutable closing : bool;
}

let ordered q =
  Hashtbl.fold (fun _ j xs -> j :: xs) q.jobs []
  |> List.sort (fun a b -> Int.compare a.id b.id)
let job_json j =
  `Assoc [
    "job_id", `Int j.id;
    "program", `String j.spec.program;
    "args", `List (List.map (fun s -> `String s) j.spec.args);
    "cwd", `String j.spec.cwd;
    "priority", `Int j.priority;
    "state", `String (state_name j.state);
    "resources", assoc_quantities j.spec.resources;
    "allocated_resources", assoc_quantities
      (if j.state = Active || j.state = Cancelling then j.spec.resources else []);
    "pid", (match j.process with Some p -> `Int p.pid | None -> `Null);
    "output_encoding", `String "hex";
    "stdout", `String (hex (Buffer.contents j.out));
    "stderr", `String (hex (Buffer.contents j.err));
    "result", (match j.result with Some r -> r | None -> `Null)
  ]
let transition j state =
  let previous = j.state in
  j.state <- state;
  emit (`Assoc ["type", `String "event";
    "event", `String "state_changed";
    "job_id", `Int j.id;
    "from", `String (state_name previous);
    "to", `String (state_name state);
    "job", job_json j])
let initial_event j =
  emit (`Assoc ["type", `String "event";
    "event", `String "state_changed"; "job_id", `Int j.id;
    "from", `Null; "to", `String "waiting"; "job", job_json j])
let adjust q j sign =
  List.iter (fun (k,n) ->
    Hashtbl.replace q.used k (Hashtbl.find q.used k + sign * n)) j.spec.resources
let compatible q j =
  List.for_all (fun (k,n) ->
    n <= List.assoc k q.config.capacities - Hashtbl.find q.used k) j.spec.resources
let drain s =
  let bytes = Bytes.create 16384 in
  let rec loop budget =
    if s.opened && budget > 0 then
      try
        let n = Unix.read s.fd bytes 0 (min budget (Bytes.length bytes)) in
        if n = 0 then (s.opened <- false; close s.fd)
        else (Buffer.add_subbytes s.buffer bytes 0 n; loop (budget-n))
      with
      | Unix.Unix_error ((Unix.EAGAIN | Unix.EWOULDBLOCK), _, _) -> ()
      | Unix.Unix_error (Unix.EINTR, _, _) -> loop budget
  in loop 262144
let drain_final s =
  (* A dead direct child cannot produce more bytes. Snapshot its pipes without
     waiting for descendants which might have inherited stdout/stderr. *)
  let rec loop () =
    let before = Buffer.length s.buffer in
    drain s;
    if s.opened && Buffer.length s.buffer > before then loop ()
  in
  loop ();
  if s.opened then (s.opened <- false; close s.fd)

let spawn j =
  let owned = ref [] in
  let pipe () =
    let a,b = Unix.pipe ~cloexec:true () in
    owned := a :: b :: !owned; a,b
  in
  try
    let or_, ow = pipe () in
    let er, ew = pipe () in
    let sr, sw = pipe () in
    let null = Unix.openfile "/dev/null" [Unix.O_RDONLY; Unix.O_CLOEXEC] 0 in
    owned := null :: !owned;
    match Unix.fork () with
    | 0 ->
        (try
           Sys.set_signal Sys.sigpipe Sys.Signal_default;
           Unix.dup2 null Unix.stdin;
           Unix.dup2 ow Unix.stdout;
           Unix.dup2 ew Unix.stderr;
           List.iter (fun fd -> if fd <> sw then close fd) !owned;
           Unix.chdir j.spec.cwd;
           Unix.execvp j.spec.program
             (Array.of_list (j.spec.program :: j.spec.args))
         with e ->
           let text = exception_text e in
           (try
              let b = Bytes.of_string text in
              let rec write off =
                if off < Bytes.length b then
                  let n = Unix.write sw b off (Bytes.length b-off) in
                  if n > 0 then write (off+n)
              in write 0
            with _ -> ());
           Unix._exit 127)
    | pid ->
        List.iter close [ow; ew; sw; null];
        List.iter Unix.set_nonblock [or_; er; sr];
        let startup = Buffer.create 128 in
        let stream fd buffer = {fd; buffer; opened = true} in
        {pid; streams = [stream or_ j.out; stream er j.err; stream sr startup];
         startup; kill_at = None}
  with e -> List.iter close !owned; raise e

let launch q j =
  adjust q j 1;
  q.active <- q.active + 1;
  try
    let p = spawn j in
    j.process <- Some p;
    transition j Active
  with e ->
    adjust q j (-1);
    q.active <- q.active - 1;
    j.result <- Some (`Assoc ["kind", `String "spawn_error";
                             "message", `String (exception_text e)]);
    transition j Failed
let schedule q =
  if not q.paused then (
    let candidates = ordered q
      |> List.filter (fun j -> j.state = Waiting)
      |> List.sort (fun a b ->
        let c = Int.compare b.priority a.priority in
        if c <> 0 then c else Int.compare a.id b.id) in
    List.iter (fun j ->
      if q.active < q.config.max_processes && compatible q j then launch q j)
      candidates)
let signal p s =
  try Unix.kill p.pid s with
  | Unix.Unix_error (Unix.ESRCH, _, _) -> ()
let status_json = function
  | Unix.WEXITED n -> `Assoc ["kind", `String "exit"; "code", `Int n]
  | Unix.WSIGNALED n -> `Assoc ["kind", `String "signal"; "signal", `Int n]
  | Unix.WSTOPPED n -> `Assoc ["kind", `String "stopped"; "signal", `Int n]
let poll q =
  List.iter (fun j -> match j.process with
    | None -> ()
    | Some p ->
        List.iter drain p.streams;
        let pid, status =
          try Unix.waitpid [Unix.WNOHANG] p.pid with
          | Unix.Unix_error (Unix.EINTR, _, _) -> 0, Unix.WEXITED 0
        in
        if pid <> 0 then (
          List.iter drain_final p.streams;
          let cancelled = j.state = Cancelling in
          let startup_error = Buffer.contents p.startup in
          j.result <- Some (
            if cancelled then `Assoc ["kind", `String "cancelled";
                                       "termination", status_json status]
            else if startup_error <> "" then
              `Assoc ["kind", `String "spawn_error";
                      "message", `String startup_error]
            else status_json status);
          adjust q j (-1);
          q.active <- q.active - 1;
          j.process <- None;
          let next = if cancelled then Cancelled
            else if startup_error = "" && status = Unix.WEXITED 0 then Completed
            else Failed in
          transition j next
        ) else (
          match p.kill_at with
          | Some t when Unix.gettimeofday () >= t ->
              signal p Sys.sigkill; p.kill_at <- None
          | _ -> ())) (ordered q)
let shutdown q = q.closing <- true; q.paused <- false
let find_job q id = match Hashtbl.find_opt q.jobs id with
  | Some j -> j | None -> bad (Printf.sprintf "unknown job_id: %d" id)
let validate q spec =
  if spec.program = "" then bad "program must not be empty";
  let no_nul s = if String.contains s '\000' then bad "NUL in process argument or path" in
  List.iter no_nul (spec.program :: spec.cwd :: spec.args);
  unique spec.resources;
  List.iter (fun (k,n) ->
    match List.assoc_opt k q.config.capacities with
    | None -> bad ("unknown resource: " ^ k)
    | Some capacity ->
        if n < 0 then bad ("negative quantity: " ^ k);
        if n > capacity then bad ("quantity exceeds total capacity: " ^ k)) spec.resources
let execute q cmd =
  try
    if q.closing && (match cmd with Inspect _ | List -> false | _ -> true)
    then Error "shutdown in progress"
    else Success (match cmd with
      | Submit spec ->
          validate q spec;
          if q.next_id = max_int then bad "job identifier space exhausted";
          let j = {id = q.next_id; spec; priority = spec.priority;
                   state = Waiting; out = Buffer.create 256; err = Buffer.create 256;
                   process = None; result = None} in
          q.next_id <- q.next_id + 1;
          Hashtbl.add q.jobs j.id j;
          initial_event j;
          `Assoc ["job_id", `Int j.id]
      | Reprioritize (id, priority) ->
          let j = find_job q id in
          if j.state <> Waiting then bad "only waiting jobs can be reprioritized";
          j.priority <- priority;
          job_json j
      | Pause -> q.paused <- true; `Assoc ["paused", `Bool true]
      | Resume -> q.paused <- false; `Assoc ["paused", `Bool false]
      | Cancel id ->
          let j = find_job q id in
          (match j.state with
           | Waiting ->
               j.result <- Some (`Assoc ["kind", `String "cancelled";
                                        "before_start", `Bool true]);
               transition j Cancelled
           | Active ->
               let p = Option.get j.process in
               signal p Sys.sigterm;
               p.kill_at <- Some (Unix.gettimeofday () +. 1.0);
               transition j Cancelling
           | Cancelling -> ()
           | _ -> bad "job is already terminal");
          job_json j
      | Inspect id -> job_json (find_job q id)
      | List -> `Assoc ["paused", `Bool q.paused; "closing", `Bool q.closing;
                         "jobs", `List (List.map job_json (ordered q))]
      | Shutdown -> shutdown q; `Assoc ["closing", `Bool true])
  with Invalid_argument s -> Error s
     | Unix.Unix_error _ as e -> Error (exception_text e)
let reply id = function
  | Success data -> emit (`Assoc ["type", `String "response";
      "request_id", id; "ok", `Bool true; "data", data])
  | Error message -> emit (`Assoc ["type", `String "response";
      "request_id", id; "ok", `Bool false; "error", `String message])
let handle_line q line =
  let id = ref `Null in
  (try
     let json = Yojson.Safe.from_string line in
     (match json with `Assoc xs ->
        (match List.assoc_opt "request_id" xs with Some x -> id := x | None -> ())
       | _ -> ());
     let request_id, command = command_of_json json in
     reply request_id (execute q command)
   with
   | (Invalid_argument _ | Yojson.Json_error _) as e ->
       reply !id (Error (exception_text e)));
  schedule q
let finished q =
  q.closing && Hashtbl.fold (fun _ j acc -> acc && terminal j.state) q.jobs true
let summary q =
  let jobs = ordered q in
  let count s = List.length (List.filter (fun j -> j.state = s) jobs) in
  emit (`Assoc ["type", `String "summary";
    "counts", `Assoc ["total", `Int (List.length jobs);
                       "completed", `Int (count Completed);
                       "failed", `Int (count Failed);
                       "cancelled", `Int (count Cancelled)];
    "jobs", `List (List.map job_json jobs)])

let run config =
  (* Validate even configurations constructed directly through the public API. *)
  let config = config_of_json (`Assoc [
    "resources", assoc_quantities config.capacities;
    "max_processes", `Int config.max_processes]) in
  let q = {config; used = Hashtbl.create 16; jobs = Hashtbl.create 32;
           next_id = 1; active = 0; paused = false; closing = false} in
  List.iter (fun (k,_) -> Hashtbl.add q.used k 0) config.capacities;
  Sys.set_signal Sys.sigpipe Sys.Signal_ignore;
  Unix.set_nonblock Unix.stdin;
  Unix.set_close_on_exec Unix.stdin;
  let input_open = ref true in
  let partial = Buffer.create 1024 in
  let bytes = Bytes.create 65536 in
  let consume n =
    for i = 0 to n - 1 do
      let c = Bytes.get bytes i in
      if c = '\n' then (
        let line = Buffer.contents partial in
        Buffer.clear partial;
        handle_line q line
      ) else Buffer.add_char partial c
    done
  in
  let rec loop () =
    poll q;
    schedule q;
    if finished q then summary q
    else (
      let descriptors = Hashtbl.fold (fun _ j acc ->
        match j.process with
        | None -> acc
        | Some p -> List.fold_left (fun acc s ->
            if s.opened then s.fd :: acc else acc) acc p.streams) q.jobs [] in
      let descriptors = if !input_open then Unix.stdin :: descriptors else descriptors in
      let readable, _, _ =
        try Unix.select descriptors [] [] 0.05 with
        | Unix.Unix_error (Unix.EINTR, _, _) -> [], [], [] in
      if !input_open && List.mem Unix.stdin readable then (
        let n =
          try Unix.read Unix.stdin bytes 0 (Bytes.length bytes) with
          | Unix.Unix_error ((Unix.EAGAIN | Unix.EWOULDBLOCK | Unix.EINTR), _, _) -> -1 in
        if n = 0 then (
          input_open := false;
          if Buffer.length partial > 0 then (
            let line = Buffer.contents partial in
            Buffer.clear partial;
            handle_line q line);
          shutdown q;
          schedule q
        ) else if n > 0 then consume n
      );
      loop ()
    )
  in loop ()

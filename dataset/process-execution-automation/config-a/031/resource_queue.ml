type state = Waiting | Running | Cancelling | Completed | Failed | Cancelled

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
  | Pause
  | Resume
  | Cancel of int
  | Inspect of int
  | List
  | Shutdown

type response = Ok of Yojson.Safe.t | Error of string

type result =
  | Exit of int
  | Signal of int
  | Start_error of string
  | Cancelled_before_start

type config = { capacities : (string * int) list; max_processes : int }

type process = {
  pid : int;
  mutable out_fd : Unix.file_descr option;
  mutable err_fd : Unix.file_descr option;
  mutable launch_fd : Unix.file_descr option;
  launch_error : Buffer.t;
  mutable status : Unix.process_status option;
  mutable kill_at : float option;
}

type job = {
  id : int;
  spec : spec;
  mutable priority : int;
  mutable state : state;
  mutable assigned : (string * int) list;
  stdout : Buffer.t;
  stderr : Buffer.t;
  mutable result : result option;
  mutable process : process option;
}

type t = {
  config : config;
  used : (string, int) Hashtbl.t;
  jobs : (int, job) Hashtbl.t;
  mutable next_id : int;
  mutable paused : bool;
  mutable closing : bool;
  emit : Yojson.Safe.t -> unit;
}

let state_name = function
  | Waiting -> "waiting" | Running -> "running" | Cancelling -> "cancelling"
  | Completed -> "completed" | Failed -> "failed" | Cancelled -> "cancelled"

let assoc xs = `Assoc xs
let integer n = `Int n
let string s = `String s
let quantities xs = assoc (List.map (fun (k,v) -> k, integer v) xs)
let invalid s = invalid_arg s

let object_fields = function `Assoc xs -> xs | _ -> invalid "Expected a JSON object"
let unique xs =
  let seen = Hashtbl.create 16 in
  List.iter (fun (k,_) ->
    if Hashtbl.mem seen k then invalid ("Duplicate field: " ^ k);
    Hashtbl.add seen k ()) xs;
  xs
let field xs k = match List.assoc_opt k xs with
  | Some v -> v | None -> invalid ("Missing field: " ^ k)
let as_string = function `String s -> s | _ -> invalid "Expected a string"
let as_int = function `Int n -> n | _ -> invalid "Expected a machine-sized integer"
let resource_map j =
  unique (object_fields j) |> List.map (fun (k,v) -> k, as_int v)
let no_nul label s =
  if String.contains s '\000' then invalid (label ^ " contains NUL")

let config_of_json j =
  let xs = unique (object_fields j) in
  let capacities = resource_map (field xs "resources") in
  List.iter (fun (k,n) ->
    if k = "" then invalid "Resource names must not be empty";
    if n <= 0 then invalid ("Capacity must be positive: " ^ k)) capacities;
  let max_processes = as_int (field xs "max_processes") in
  if max_processes <= 0 then invalid "max_processes must be positive";
  { capacities; max_processes }

let command_of_json j =
  let xs = unique (object_fields j) in
  let request_id = field xs "request_id" in
  (match request_id with
   | `String _ | `Int _ -> ()
   | _ -> invalid "request_id must be a string or integer");
  let id () = as_int (field xs "job_id") in
  let command = match as_string (field xs "command") with
    | "submit" ->
        let program = as_string (field xs "program") in
        let args = match field xs "args" with
          | `List ys -> List.map as_string ys
          | _ -> invalid "args must be an array of strings" in
        let cwd = as_string (field xs "cwd") in
        if program = "" then invalid "program must not be empty";
        no_nul "program" program;
        no_nul "cwd" cwd;
        List.iter (no_nul "argument") args;
        Submit { program; args; cwd;
                 priority = as_int (field xs "priority");
                 resources = resource_map (field xs "resources") }
    | "reprioritize" -> Reprioritize (id (), as_int (field xs "priority"))
    | "pause" -> Pause | "resume" -> Resume
    | "cancel" -> Cancel (id ()) | "inspect" -> Inspect (id ())
    | "list" -> List | "shutdown" -> Shutdown
    | s -> invalid ("Unknown command: " ^ s)
  in
  request_id, command

(* Output is byte-preserving even when child streams are not UTF-8. *)
let base64 s =
  let alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/" in
  let n = String.length s in
  let b = Buffer.create n in
  let put i = Buffer.add_char b alphabet.[i] in
  let rec loop i =
    if i < n then begin
      let a = Char.code s.[i] in
      let c = if i+1 < n then Char.code s.[i+1] else 0 in
      let d = if i+2 < n then Char.code s.[i+2] else 0 in
      put (a lsr 2);
      put (((a land 3) lsl 4) lor (c lsr 4));
      if i+1 < n then put (((c land 15) lsl 2) lor (d lsr 6))
      else Buffer.add_char b '=';
      if i+2 < n then put (d land 63) else Buffer.add_char b '=';
      loop (i+3)
    end
  in loop 0; Buffer.contents b

let result_json = function
  | Exit n -> assoc ["kind", string "exit"; "code", integer n]
  | Signal n -> assoc ["kind", string "signal"; "signal", integer n]
  | Start_error s -> assoc ["kind", string "start_error"; "message", string s]
  | Cancelled_before_start -> assoc ["kind", string "cancelled_before_start"]

let job_json j =
  assoc ["job_id", integer j.id; "state", string (state_name j.state);
         "program", string j.spec.program;
         "args", `List (List.map string j.spec.args);
         "cwd", string j.spec.cwd; "priority", integer j.priority;
         "resources", quantities j.spec.resources;
         "assigned", quantities j.assigned;
         "pid", (match j.process with None -> `Null | Some p -> integer p.pid);
         "output_encoding", string "base64";
         "stdout_base64", string (base64 (Buffer.contents j.stdout));
         "stderr_base64", string (base64 (Buffer.contents j.stderr));
         "result", (match j.result with None -> `Null | Some r -> result_json r)]

let all_jobs t =
  Hashtbl.fold (fun _ j acc -> j :: acc) t.jobs []
  |> List.sort (fun a b -> compare a.id b.id)

let transition t j state =
  let previous = j.state in
  j.state <- state;
  t.emit (assoc ["type", string "event"; "event", string "state_changed";
                "job_id", integer j.id;
                "from", string (state_name previous);
                "to", string (state_name state); "job", job_json j])

let create config emit =
  (* Validate even when called directly, rather than through config_of_json. *)
  ignore (config_of_json (assoc ["resources", quantities config.capacities;
                                "max_processes", integer config.max_processes]));
  let used = Hashtbl.create 16 in
  List.iter (fun (k,_) -> Hashtbl.add used k 0) config.capacities;
  { config; used; jobs = Hashtbl.create 64; next_id = 1;
    paused = false; closing = false; emit }

let validate_resources t xs =
  ignore (unique (List.map (fun (k,n) -> k, integer n) xs));
  List.iter (fun (k,n) ->
    match List.assoc_opt k t.config.capacities with
    | None -> invalid ("Unknown resource: " ^ k)
    | Some cap ->
        if n < 0 then invalid ("Negative quantity for resource: " ^ k);
        if n > cap then invalid ("Request exceeds total capacity: " ^ k)) xs

let reserve t j =
  List.iter (fun (k,n) -> Hashtbl.replace t.used k (Hashtbl.find t.used k + n))
    j.spec.resources;
  j.assigned <- j.spec.resources

let release t j =
  List.iter (fun (k,n) -> Hashtbl.replace t.used k (Hashtbl.find t.used k - n))
    j.assigned;
  j.assigned <- []

let close fd = try Unix.close fd with Unix.Unix_error _ -> ()
let close_option = function None -> () | Some fd -> close fd

let child_error fd exn =
  let message = Printexc.to_string exn in
  (* Keep the diagnostic below a pipe's minimum atomic write size. *)
  let message = String.sub message 0 (min 400 (String.length message)) in
  let bytes = Bytes.of_string message in
  let rec write offset =
    if offset < Bytes.length bytes then
      try
        let n = Unix.write fd bytes offset (Bytes.length bytes - offset) in
        if n > 0 then write (offset+n)
      with Unix.Unix_error (Unix.EINTR,_,_) -> write offset
  in
  (try write 0 with _ -> ());
  Unix._exit 127

let start t j =
  reserve t j;
  let opened = ref [] in
  let pipe () =
    let r,w = Unix.pipe ~cloexec:true () in
    opened := r :: w :: !opened; r,w
  in
  try
    let out_r,out_w = pipe () in
    let err_r,err_w = pipe () in
    let launch_r,launch_w = pipe () in
    (* All parent pipe descriptors have close-on-exec set. The child closes
       its own unused ends before exec; other jobs' ends disappear at exec. *)
    Unix.set_nonblock out_r;
    Unix.set_nonblock err_r;
    Unix.set_nonblock launch_r;
    let pid = Unix.fork () in
    if pid = 0 then begin
      try
        close out_r; close err_r; close launch_r;
        let input = Unix.openfile "/dev/null" [Unix.O_RDONLY; Unix.O_CLOEXEC] 0 in
        Unix.dup2 input Unix.stdin;
        Unix.dup2 out_w Unix.stdout;
        Unix.dup2 err_w Unix.stderr;
        if input <> Unix.stdin then close input;
        if out_w <> Unix.stdout then close out_w;
        if err_w <> Unix.stderr then close err_w;
        Unix.chdir j.spec.cwd;
        Unix.execvp j.spec.program (Array.of_list (j.spec.program :: j.spec.args))
      with exn -> child_error launch_w exn
    end;
    close out_w; close err_w; close launch_w;
    j.process <- Some { pid; out_fd = Some out_r; err_fd = Some err_r;
                       launch_fd = Some launch_r; launch_error = Buffer.create 128;
                       status = None; kill_at = None };
    transition t j Running
  with exn ->
    List.iter close !opened;
    release t j;
    j.result <- Some (Start_error (Printexc.to_string exn));
    transition t j Failed

let live_count t =
  Hashtbl.fold (fun _ j n -> match j.process with
    | Some { status = None; _ } -> n+1 | _ -> n) t.jobs 0

let fits t j =
  List.for_all (fun (k,n) ->
    n <= List.assoc k t.config.capacities - Hashtbl.find t.used k)
    j.spec.resources

let schedule t =
  if not t.paused then begin
    let waiting = all_jobs t |> List.filter (fun j -> j.state = Waiting)
      |> List.sort (fun a b ->
        let c = compare b.priority a.priority in
        if c <> 0 then c else compare a.id b.id) in
    List.iter (fun j ->
      if live_count t < t.config.max_processes && fits t j then start t j) waiting
  end

let shutdown t = t.closing <- true; t.paused <- false

let signal pid value =
  try Unix.kill pid value with Unix.Unix_error (Unix.ESRCH,_,_) -> ()

let handle t command =
  try
    if t.closing && (match command with Inspect _ | List -> false | _ -> true)
    then Error "Shutdown is in progress; only inspect and list are allowed"
    else
      let find id = match Hashtbl.find_opt t.jobs id with
        | Some j -> j | None -> invalid ("Unknown job_id: " ^ string_of_int id) in
      match command with
      | Submit spec ->
          validate_resources t spec.resources;
          if spec.program = "" then invalid "program must not be empty";
          no_nul "program" spec.program; no_nul "cwd" spec.cwd;
          List.iter (no_nul "argument") spec.args;
          if t.next_id = max_int then invalid "Job identifier space exhausted";
          let id = t.next_id in
          t.next_id <- id+1;
          let j = { id; spec; priority = spec.priority; state = Waiting;
                    assigned = []; stdout = Buffer.create 256;
                    stderr = Buffer.create 256; result = None; process = None } in
          Hashtbl.add t.jobs id j;
          t.emit (assoc ["type", string "event"; "event", string "state_changed";
                        "job_id", integer id; "from", `Null;
                        "to", string "waiting"; "job", job_json j]);
          Ok (job_json j)
      | Reprioritize (id,priority) ->
          let j = find id in
          if j.state <> Waiting then invalid "Only waiting jobs can be reprioritized";
          j.priority <- priority;
          Ok (job_json j)
      | Pause -> t.paused <- true; Ok (assoc ["paused", `Bool true])
      | Resume -> t.paused <- false; Ok (assoc ["paused", `Bool false])
      | Cancel id ->
          let j = find id in
          (match j.state with
           | Waiting ->
               j.result <- Some Cancelled_before_start;
               transition t j Cancelled
           | Running ->
               (match j.process with
                | Some p ->
                    if p.status = None then begin
                      signal p.pid Sys.sigterm;
                      p.kill_at <- Some (Unix.gettimeofday () +. 1.0)
                    end;
                    transition t j Cancelling
                | None -> assert false)
           | Cancelling -> ()
           | _ -> invalid "Job is already terminal");
          Ok (job_json j)
      | Inspect id -> Ok (job_json (find id))
      | List ->
          Ok (assoc ["paused", `Bool t.paused; "closing", `Bool t.closing;
                     "used", quantities (List.map (fun (k,_) ->
                       k, Hashtbl.find t.used k) t.config.capacities);
                     "jobs", `List (List.map job_json (all_jobs t))])
      | Shutdown -> shutdown t; Ok (assoc ["closing", `Bool true])
  with
  | Invalid_argument s -> Error s
  | Unix.Unix_error (e,fn,arg) -> Error (fn ^ "(" ^ arg ^ "): " ^ Unix.error_message e)

let descriptors t =
  Hashtbl.fold (fun _ j acc -> match j.process with
    | None -> acc
    | Some p -> List.fold_left (fun acc -> function None -> acc | Some fd -> fd::acc)
                  acc [p.out_fd; p.err_fd; p.launch_fd]) t.jobs []

let read_stream fd buffer =
  let bytes = Bytes.create 8192 in
  let rec loop budget =
    if budget <= 0 then false
    else try
      let n = Unix.read fd bytes 0 (min budget (Bytes.length bytes)) in
      if n = 0 then (close fd; true)
      else (Buffer.add_subbytes buffer bytes 0 n; loop (budget-n))
    with
    | Unix.Unix_error ((Unix.EAGAIN | Unix.EWOULDBLOCK),_,_) -> false
    | Unix.Unix_error (Unix.EINTR,_,_) -> loop budget
  in loop 65536

let poll t readable =
  let now = Unix.gettimeofday () in
  List.iter (fun j -> match j.process with
    | None -> ()
    | Some p ->
        let drain fd buffer = match fd with
          | Some f when List.mem f readable ->
              if read_stream f buffer then None else fd
          | _ -> fd in
        p.out_fd <- drain p.out_fd j.stdout;
        p.err_fd <- drain p.err_fd j.stderr;
        p.launch_fd <- drain p.launch_fd p.launch_error;
        if p.status = None then begin
          let rec reap () =
            try
              let pid,status = Unix.waitpid [Unix.WNOHANG] p.pid in
              if pid <> 0 then begin
                p.status <- Some status;
                p.kill_at <- None;
                release t j
              end
            with Unix.Unix_error (Unix.EINTR,_,_) -> reap ()
          in reap ();
          match p.status,p.kill_at with
          | None,Some deadline when now >= deadline ->
              signal p.pid Sys.sigkill; p.kill_at <- None
          | _ -> ()
        end;
        match p.status,p.out_fd,p.err_fd,p.launch_fd with
        | Some status,None,None,None ->
            let result =
              if Buffer.length p.launch_error > 0 then
                Start_error (Buffer.contents p.launch_error)
              else match status with
                | Unix.WEXITED n -> Exit n
                | Unix.WSIGNALED n -> Signal n
                | Unix.WSTOPPED n -> Signal n in
            j.result <- Some result;
            let final = if j.state = Cancelling then Cancelled
              else match result with Exit 0 -> Completed | _ -> Failed in
            j.process <- None;
            transition t j final
        | _ -> ()) (all_jobs t)

let finished t =
  t.closing && Hashtbl.fold (fun _ j ok ->
    ok && (match j.state with Completed | Failed | Cancelled -> true | _ -> false))
    t.jobs true

let summary t =
  let jobs = all_jobs t in
  let states = [Waiting; Running; Cancelling; Completed; Failed; Cancelled] in
  assoc ["type", string "summary";
         "total", integer (List.length jobs);
         "counts", assoc (List.map (fun state ->
           state_name state,
           integer (List.fold_left (fun n j -> if j.state = state then n+1 else n) 0 jobs)) states);
         "jobs", `List (List.map job_json jobs)]

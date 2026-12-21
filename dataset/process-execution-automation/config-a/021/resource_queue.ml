open Yojson.Basic.Util

type state = Waiting | Running | Cancelling | Completed | Failed | Cancelled

type command =
  | Submit of string * string list * string * int * (string * int) list
  | Reprioritize of int * int | Pause | Resume | Cancel of int
  | Inspect of int | List | Shutdown

type response = { request_id : Yojson.Basic.t; ok : bool; payload : Yojson.Basic.t }

type job = {
  id : int; program : string; args : string list; cwd : string;
  mutable priority : int; resources : (string * int) list;
  mutable state : state; mutable pid : int option;
  mutable out_fd : Unix.file_descr option; mutable err_fd : Unix.file_descr option;
  stdout : Buffer.t; stderr : Buffer.t;
  mutable result : Yojson.Basic.t; mutable kill_at : float option;
}

type t = {
  capacities : (string, int) Hashtbl.t; used : (string, int) Hashtbl.t;
  limit : int; mutable next_id : int; mutable jobs : job list;
  mutable paused : bool; mutable closing : bool;
}

let state_name = function Waiting -> "waiting" | Running -> "running" | Cancelling -> "cancelling" | Completed -> "completed" | Failed -> "failed" | Cancelled -> "cancelled"
let emit j = print_endline (Yojson.Basic.to_string j); flush stdout
let obj fields = `Assoc fields
let int n = `Int n
let string s = `String s
let assoc_unique = function
  | `Assoc xs ->
      let seen = Hashtbl.create 8 in
      List.iter (fun (k, _) -> if Hashtbl.mem seen k then failwith ("duplicate key: " ^ k); Hashtbl.add seen k ()) xs; xs
  | _ -> failwith "expected an object"
let field name json = match List.assoc_opt name (assoc_unique json) with Some x -> x | None -> failwith ("missing field: " ^ name)
let as_int = function `Int x -> x | _ -> failwith "expected integer"
let as_string = function `String x -> x | _ -> failwith "expected string"
let resources json = List.map (fun (k,v) -> (k, as_int v)) (assoc_unique json)
let config json =
  let capacities = Hashtbl.create 8 and used = Hashtbl.create 8 in
  List.iter (fun (k,v) -> if v <= 0 then failwith ("capacity must be positive: " ^ k); Hashtbl.add capacities k v; Hashtbl.add used k 0) (resources (field "resources" json));
  let limit = as_int (field "max_processes" json) in
  if limit <= 0 then failwith "max_processes must be positive";
  { capacities; used; limit; next_id = 1; jobs = []; paused = false; closing = false }
let parse j =
  match as_string (field "command" j) with
  | "submit" ->
      let args = match field "args" j with `List xs -> List.map as_string xs | _ -> failwith "args must be an array" in
      Submit (as_string (field "program" j), args, as_string (field "cwd" j), as_int (field "priority" j), resources (field "resources" j))
  | "reprioritize" -> Reprioritize (as_int (field "job_id" j), as_int (field "priority" j))
  | "pause" -> Pause | "resume" -> Resume | "cancel" -> Cancel (as_int (field "job_id" j))
  | "inspect" -> Inspect (as_int (field "job_id" j)) | "list" -> List | "shutdown" -> Shutdown
  | s -> failwith ("unknown command: " ^ s)
let snapshot j = obj ["id", int j.id; "program", string j.program; "args", `List (List.map string j.args); "cwd", string j.cwd; "priority", int j.priority; "state", string (state_name j.state); "resources", obj (List.map (fun (k,v) -> k,int v) j.resources); "allocated", obj (if j.state = Running || j.state = Cancelling then List.map (fun (k,v) -> k,int v) j.resources else []); "stdout", string (Buffer.contents j.stdout); "stderr", string (Buffer.contents j.stderr); "result", j.result]
let transition j state = j.state <- state; emit (obj ["type", string "event"; "job_id", int j.id; "state", string (state_name state); "result", j.result])
let reply r = emit (obj ["type", string "response"; "request_id", r.request_id; "ok", `Bool r.ok; (if r.ok then "result" else "error"), r.payload])
let find t id = match List.find_opt (fun j -> j.id = id) t.jobs with Some j -> j | None -> failwith "unknown job_id"
let validate t rs = List.iter (fun (k,v) -> match Hashtbl.find_opt t.capacities k with None -> failwith ("unknown resource: " ^ k) | Some cap -> if v < 0 then failwith ("negative quantity: " ^ k) else if v > cap then failwith ("quantity exceeds capacity: " ^ k)) rs
let allocate t j sign = List.iter (fun (k,v) -> Hashtbl.replace t.used k (Hashtbl.find t.used k + sign * v)) j.resources
let close_opt = function None -> () | Some fd -> (try Unix.close fd with Unix.Unix_error _ -> ())
let set_nonblock fd = Unix.set_nonblock fd; Unix.set_close_on_exec fd
let launch t j =
  allocate t j 1;
  let descriptors = ref [] in
  let pipe () = let a,b = Unix.pipe ~cloexec:true () in descriptors := a :: b :: !descriptors; (a,b) in
  try
    let or_,ow = pipe () and er,ew = pipe () and xr,xw = pipe () in
    set_nonblock or_; set_nonblock er;
    let pid = Unix.fork () in
    if pid = 0 then (try
      Unix.close or_; Unix.close er; Unix.close xr;
      let null = Unix.openfile "/dev/null" [Unix.O_RDONLY] 0 in
      Unix.dup2 null Unix.stdin; Unix.dup2 ow Unix.stdout; Unix.dup2 ew Unix.stderr;
      if null <> Unix.stdin then Unix.close null;
      Unix.close ow; Unix.close ew;
      Unix.chdir j.cwd;
      Unix.execvp j.program (Array.of_list (j.program :: j.args))
    with ex ->
      let msg = Printexc.to_string ex in
      (try ignore (Unix.write_substring xw msg 0 (String.length msg)) with _ -> ()); Unix._exit 127)
    else (
      Unix.close ow; Unix.close ew; Unix.close xw;
      j.pid <- Some pid; j.out_fd <- Some or_; j.err_fd <- Some er;
      (* The close-on-exec pipe reports setup failures without confusing them with exit 127. *)
      let b = Bytes.create 4096 in
      let n = try Unix.read xr b 0 4096 with Unix.Unix_error _ -> 0 in
      Unix.close xr;
      if n > 0 then j.result <- obj ["start_error", string (Bytes.sub_string b 0 n)];
      transition j Running)
  with ex ->
    List.iter (fun fd -> try Unix.close fd with _ -> ()) !descriptors;
    allocate t j (-1); j.result <- obj ["start_error", string (Printexc.to_string ex)]; transition j Failed
let active t = List.fold_left (fun n j -> if j.pid <> None then n+1 else n) 0 t.jobs
let fits t j = List.for_all (fun (k,v) -> v <= Hashtbl.find t.capacities k - Hashtbl.find t.used k) j.resources
let rec schedule t =
  if not t.paused && active t < t.limit then
    let candidates = List.filter (fun j -> j.state = Waiting && fits t j) t.jobs in
    match List.sort (fun a b -> let c = compare b.priority a.priority in if c <> 0 then c else compare a.id b.id) candidates with
    | [] -> () | j::_ -> launch t j; schedule t
let shutdown t = t.closing <- true; t.paused <- false
let handle t request_id command =
  try
    if t.closing && (match command with Inspect _ | List -> false | _ -> true) then failwith "shutdown in progress";
    let payload = match command with
    | Submit (program,args,cwd,priority,resources) ->
        validate t resources;
        let j = { id=t.next_id; program; args; cwd; priority; resources; state=Waiting; pid=None; out_fd=None; err_fd=None; stdout=Buffer.create 256; stderr=Buffer.create 256; result=`Null; kill_at=None } in
        t.next_id <- t.next_id + 1; t.jobs <- t.jobs @ [j]; transition j Waiting; obj ["job_id",int j.id]
    | Reprioritize (id,p) -> let j = find t id in if j.state <> Waiting then failwith "job is not waiting"; j.priority <- p; snapshot j
    | Pause -> t.paused <- true; `Null
    | Resume -> t.paused <- false; `Null
    | Cancel id -> let j = find t id in (match j.state with
        | Waiting -> j.result <- obj ["reason",string "cancelled"]; transition j Cancelled
        | Running -> (match j.pid with Some pid -> (try Unix.kill pid Sys.sigterm with Unix.Unix_error (Unix.ESRCH,_,_) -> ()) | None -> ()); j.kill_at <- Some (Unix.gettimeofday () +. 1.); transition j Cancelling
        | _ -> failwith "job cannot be cancelled"); snapshot j
    | Inspect id -> snapshot (find t id)
    | List -> `List (List.map snapshot t.jobs)
    | Shutdown -> shutdown t; `Null in
    reply {request_id; ok=true; payload}; schedule t
  with ex -> reply {request_id; ok=false; payload=string (Printexc.to_string ex)}
let read_stream j is_out fd =
  let b = Bytes.create 8192 in
  let rec drain () =
    try let n = Unix.read fd b 0 (Bytes.length b) in
      if n = 0 then (Unix.close fd; if is_out then j.out_fd <- None else j.err_fd <- None)
      else (Buffer.add_subbytes (if is_out then j.stdout else j.stderr) b 0 n; drain ())
    with Unix.Unix_error ((Unix.EAGAIN | Unix.EWOULDBLOCK),_,_) -> () | Unix.Unix_error (Unix.EINTR,_,_) -> drain ()
  in drain ()
let reap t =
  List.iter (fun j -> match j.pid with None -> () | Some pid ->
    (match j.kill_at with Some time when Unix.gettimeofday () >= time -> (try Unix.kill pid Sys.sigkill with Unix.Unix_error (Unix.ESRCH,_,_) -> ()); j.kill_at <- None | _ -> ());
    let got,status = try Unix.waitpid [Unix.WNOHANG] pid with Unix.Unix_error (Unix.EINTR,_,_) -> (0,Unix.WEXITED 0) in
    if got <> 0 then (
      j.pid <- None; allocate t j (-1);
      let cancelled = j.state = Cancelling in
      let start_error = j.result <> `Null in
      let status_json = match status with Unix.WEXITED n -> obj ["exit_code",int n] | Unix.WSIGNALED n -> obj ["signal",int n] | Unix.WSTOPPED n -> obj ["stopped_signal",int n] in
      j.result <- if start_error then obj ["start_error",j.result; "termination",status_json] else status_json;
      transition j (if cancelled then Cancelled else if start_error then Failed else match status with Unix.WEXITED 0 -> Completed | _ -> Failed))) t.jobs;
  schedule t
let finished t = t.closing && List.for_all (fun j -> j.state <> Waiting && j.pid = None && j.out_fd = None && j.err_fd = None) t.jobs
let summary t =
  let count s = List.length (List.filter (fun j -> j.state = s) t.jobs) in
  emit (obj ["type",string "summary"; "counts",obj ["total",int (List.length t.jobs); "completed",int (count Completed); "failed",int (count Failed); "cancelled",int (count Cancelled)]; "jobs",`List (List.map snapshot t.jobs)])
let run t =
  let input = Buffer.create 1024 and stdin_open = ref true in
  Unix.set_nonblock Unix.stdin;
  let process_line line =
    let request_id = ref `Null in
    try let json = Yojson.Basic.from_string line in request_id := field "request_id" json; let cmd = parse json in handle t !request_id cmd
    with ex -> reply {request_id = !request_id; ok=false; payload=string (Printexc.to_string ex)} in
  let consume () =
    let s = Buffer.contents input in
    Buffer.clear input;
    let start = ref 0 in
    String.iteri (fun i c -> if c = '\n' then (process_line (String.sub s !start (i - !start)); start := i+1)) s;
    Buffer.add_substring input s !start (String.length s - !start) in
  while not (finished t) do
    reap t;
    let streams = List.concat_map (fun j -> (match j.out_fd with None -> [] | Some fd -> [fd]) @ (match j.err_fd with None -> [] | Some fd -> [fd])) t.jobs in
    let fds = if !stdin_open then Unix.stdin :: streams else streams in
    let ready,_,_ = try Unix.select fds [] [] 0.1 with Unix.Unix_error (Unix.EINTR,_,_) -> ([],[],[]) in
    List.iter (fun fd ->
      if !stdin_open && fd = Unix.stdin then (
        let b = Bytes.create 8192 in
        (try let n = Unix.read fd b 0 8192 in
          if n = 0 then (stdin_open := false; if Buffer.length input > 0 then (process_line (Buffer.contents input); Buffer.clear input); shutdown t; schedule t)
          else (Buffer.add_subbytes input b 0 n; consume ())
        with Unix.Unix_error ((Unix.EAGAIN | Unix.EWOULDBLOCK | Unix.EINTR),_,_) -> ()))
      else List.iter (fun j -> if j.out_fd = Some fd then read_stream j true fd else if j.err_fd = Some fd then read_stream j false fd) t.jobs) ready
  done;
  summary t

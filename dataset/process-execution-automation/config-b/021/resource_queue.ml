open Yojson.Basic.Util

type state = Waiting | Active | Cancelling | Completed | Failed | Cancelled

type command =
  | Submit of string * string list * string * int * (string * int) list
  | Reprioritize of int * int | Pause | Resume | Cancel of int
  | Inspect of int | List | Shutdown

type response = Ok of Yojson.Basic.t | Error of string

type job = {
  id : int; program : string; args : string list; cwd : string;
  mutable priority : int; resources : (string * int) list;
  mutable state : state; mutable pid : int option;
  mutable out_fd : Unix.file_descr option; mutable err_fd : Unix.file_descr option;
  stdout : Buffer.t; stderr : Buffer.t;
  mutable result : Yojson.Basic.t; mutable kill_at : float option;
  mutable reaped : bool;
}

type t = {
  capacities : (string * int) list; max_processes : int;
  mutable jobs : job list; mutable next_id : int;
  mutable paused : bool; mutable shutting_down : bool;
  emit : Yojson.Basic.t -> unit;
}

let state_name = function
  | Waiting -> "waiting" | Active -> "active" | Cancelling -> "cancelling"
  | Completed -> "completed" | Failed -> "failed" | Cancelled -> "cancelled"

let assoc_int xs = `Assoc (List.map (fun (k,v) -> k, `Int v) xs)
let json_job j = `Assoc [
  "id", `Int j.id; "program", `String j.program;
  "args", `List (List.map (fun s -> `String s) j.args);
  "cwd", `String j.cwd; "priority", `Int j.priority;
  "resources", assoc_int j.resources;
  "allocated", (if j.state = Active || j.state = Cancelling then assoc_int j.resources else `Assoc []);
  "state", `String (state_name j.state);
  "stdout", `String (Buffer.contents j.stdout); "stderr", `String (Buffer.contents j.stderr);
  "result", j.result
]

let transition q j s =
  let previous = j.state in
  j.state <- s;
  q.emit (`Assoc ["type", `String "event"; "job_id", `Int j.id;
                   "from", `String (state_name previous); "state", `String (state_name s)])

let create capacities max_processes emit =
  if max_processes <= 0 then invalid_arg "max_processes must be positive";
  let seen = Hashtbl.create 16 in
  List.iter (fun (name,n) ->
    if name = "" || n <= 0 || Hashtbl.mem seen name then invalid_arg "invalid or duplicate resource capacity";
    Hashtbl.add seen name ()) capacities;
  { capacities; max_processes; jobs = []; next_id = 1; paused = false; shutting_down = false; emit }

let find q id = match List.find_opt (fun j -> j.id = id) q.jobs with
  | Some j -> j | None -> failwith "unknown job id"

let validate_resources q resources =
  let seen = Hashtbl.create 16 in
  List.iter (fun (name,n) ->
    if Hashtbl.mem seen name then failwith ("duplicate resource: " ^ name);
    Hashtbl.add seen name ();
    let capacity = match List.assoc_opt name q.capacities with
      | Some c -> c | None -> failwith ("unknown resource: " ^ name) in
    if n < 0 then failwith ("negative resource quantity: " ^ name);
    if n > capacity then failwith ("resource quantity exceeds capacity: " ^ name)
  ) resources

let active j = j.state = Active || j.state = Cancelling
let used q name = List.fold_left (fun sum j ->
  if active j then sum + Option.value ~default:0 (List.assoc_opt name j.resources) else sum
) 0 q.jobs
let fits q j = List.for_all (fun (name,n) ->
  n <= List.assoc name q.capacities - used q name) j.resources

let close_noerr fd = try Unix.close fd with Unix.Unix_error _ -> ()
let set_nonblock fd = Unix.set_nonblock fd

let start q j =
  (* The active state reserves the complete resource set before fork. *)
  transition q j Active;
  let opened = ref [] in
  let track fd = opened := fd :: !opened; fd in
  try
    let out_r, out_w = Unix.pipe ~cloexec:true () in
    ignore (track out_r); ignore (track out_w);
    let err_r, err_w = Unix.pipe ~cloexec:true () in
    ignore (track err_r); ignore (track err_w);
    let null = track (Unix.openfile "/dev/null" [Unix.O_RDONLY; Unix.O_CLOEXEC] 0) in
    set_nonblock out_r; set_nonblock err_r;
    match Unix.fork () with
    | 0 ->
        (try
           Unix.dup2 null Unix.stdin; Unix.dup2 out_w Unix.stdout; Unix.dup2 err_w Unix.stderr;
           List.iter close_noerr !opened;
           Unix.chdir j.cwd;
           Unix.execvp j.program (Array.of_list (j.program :: j.args))
         with e ->
           let s = "start failed: " ^ Printexc.to_string e ^ "\n" in
           (try ignore (Unix.write_substring Unix.stderr s 0 (String.length s)) with _ -> ());
           Unix._exit 127)
    | pid ->
        close_noerr out_w; close_noerr err_w; close_noerr null;
        j.pid <- Some pid; j.out_fd <- Some out_r; j.err_fd <- Some err_r
  with e ->
    List.iter close_noerr !opened;
    j.result <- `Assoc ["kind", `String "start_error"; "message", `String (Printexc.to_string e)];
    j.reaped <- true; transition q j Failed

let rec schedule q =
  if not q.paused && List.length (List.filter active q.jobs) < q.max_processes then (
    let waiting = List.filter (fun j -> j.state = Waiting && fits q j) q.jobs in
    let ordered = List.sort (fun a b ->
      let c = compare b.priority a.priority in if c <> 0 then c else compare a.id b.id) waiting in
    match ordered with [] -> () | j :: _ -> start q j; schedule q)

let signal pid sig_ = try Unix.kill pid sig_ with Unix.Unix_error (Unix.ESRCH,_,_) -> ()

let execute q cmd =
  try
    if q.shutting_down && (match cmd with Inspect _ | List -> false | _ -> true)
    then failwith "shutdown in progress";
    let data = match cmd with
    | Submit (program,args,cwd,priority,resources) ->
        if program = "" then failwith "program must not be empty";
        validate_resources q resources;
        let j = { id=q.next_id; program; args; cwd; priority; resources; state=Waiting;
                  pid=None; out_fd=None; err_fd=None; stdout=Buffer.create 128; stderr=Buffer.create 128;
                  result=`Null; kill_at=None; reaped=false } in
        q.next_id <- q.next_id + 1; q.jobs <- q.jobs @ [j];
        q.emit (`Assoc ["type", `String "event"; "job_id", `Int j.id; "from", `Null; "state", `String "waiting"]);
        `Assoc ["job_id", `Int j.id]
    | Reprioritize (id,p) ->
        let j = find q id in if j.state <> Waiting then failwith "only waiting jobs can be reprioritized";
        j.priority <- p; `Assoc ["job_id", `Int id]
    | Pause -> q.paused <- true; `Assoc ["paused", `Bool true]
    | Resume -> q.paused <- false; `Assoc ["paused", `Bool false]
    | Cancel id ->
        let j = find q id in
        (match j.state with
         | Waiting -> j.result <- `Assoc ["kind", `String "cancelled"]; transition q j Cancelled
         | Active ->
             Option.iter (fun pid -> signal pid Sys.sigterm) j.pid;
             j.kill_at <- Some (Unix.gettimeofday () +. 1.0); transition q j Cancelling
         | Cancelling -> failwith "job is already cancelling"
         | _ -> failwith "job is already finished");
        `Assoc ["job_id", `Int id]
    | Inspect id -> json_job (find q id)
    | List -> `List (List.map json_job q.jobs)
    | Shutdown -> q.shutting_down <- true; q.paused <- false; `Assoc ["shutting_down", `Bool true]
    in Ok data
  with Failure s -> Error s | Unix.Unix_error (e,fn,arg) -> Error (Printf.sprintf "%s: %s %s" (Unix.error_message e) fn arg)

let parse_command json =
  let field n = member n json in
  match field "command" |> to_string with
  | "submit" ->
      let resources = field "resources" |> to_assoc |> List.map (fun (k,v) -> k,to_int v) in
      Submit (field "program" |> to_string, field "args" |> to_list |> List.map to_string,
              field "cwd" |> to_string, field "priority" |> to_int, resources)
  | "reprioritize" -> Reprioritize (field "job_id" |> to_int, field "priority" |> to_int)
  | "pause" -> Pause | "resume" -> Resume
  | "cancel" -> Cancel (field "job_id" |> to_int)
  | "inspect" -> Inspect (field "job_id" |> to_int)
  | "list" -> List | "shutdown" -> Shutdown
  | s -> failwith ("unknown command: " ^ s)

let respond q id = function
  | Ok data -> q.emit (`Assoc ["type", `String "response"; "request_id", id; "ok", `Bool true; "data", data])
  | Error message -> q.emit (`Assoc ["type", `String "response"; "request_id", id; "ok", `Bool false; "error", `String message])

let handle_line q line =
  let id = ref `Null in
  (try
     let json = Yojson.Basic.from_string line in
     id := member "request_id" json;
     if !id = `Null then failwith "request_id is required";
     let cmd = parse_command json in respond q !id (execute q cmd)
   with
   | Yojson.Json_error s | Failure s -> respond q !id (Error s)
   | Type_error (s,_) -> respond q !id (Error ("invalid command: " ^ s))
   | Invalid_argument s -> respond q !id (Error s));
  schedule q

let drain j is_stdout =
  let fd_opt = if is_stdout then j.out_fd else j.err_fd in
  match fd_opt with None -> () | Some fd ->
    let buf = Bytes.create 8192 in
    let rec loop () =
      try match Unix.read fd buf 0 (Bytes.length buf) with
      | 0 -> close_noerr fd; if is_stdout then j.out_fd <- None else j.err_fd <- None
      | n -> Buffer.add_subbytes (if is_stdout then j.stdout else j.stderr) buf 0 n; loop ()
      with Unix.Unix_error ((Unix.EAGAIN | Unix.EWOULDBLOCK),_,_) -> ()
         | Unix.Unix_error (Unix.EINTR,_,_) -> loop ()
    in loop ()

let poll q =
  let now = Unix.gettimeofday () in
  List.iter (fun j ->
    (match j.kill_at, j.pid with
     | Some deadline, Some pid when now >= deadline -> signal pid Sys.sigkill; j.kill_at <- None
     | _ -> ());
    match j.pid with
    | None -> ()
    | Some pid ->
        (try
           let got, status = Unix.waitpid [Unix.WNOHANG] pid in
           if got <> 0 then (
             j.pid <- None; j.reaped <- true; j.kill_at <- None;
             j.result <- (match status with
               | Unix.WEXITED n -> `Assoc ["kind", `String "exit"; "code", `Int n]
               | Unix.WSIGNALED n -> `Assoc ["kind", `String "signal"; "signal", `Int n]
               | Unix.WSTOPPED n -> `Assoc ["kind", `String "stopped"; "signal", `Int n]);
             let next = if j.state = Cancelling then Cancelled else
               match status with Unix.WEXITED 0 -> Completed | _ -> Failed in
             transition q j next)
         with Unix.Unix_error (Unix.EINTR,_,_) -> ())
  ) q.jobs;
  schedule q

let finished q = q.shutting_down && List.for_all (fun j ->
  j.state <> Waiting && not (active j) && j.out_fd = None && j.err_fd = None) q.jobs

let summary q =
  let count s = List.length (List.filter (fun j -> j.state = s) q.jobs) in
  `Assoc ["type", `String "summary"; "counts", `Assoc [
    "total", `Int (List.length q.jobs); "completed", `Int (count Completed);
    "failed", `Int (count Failed); "cancelled", `Int (count Cancelled)];
    "jobs", `List (List.map json_job q.jobs)]

let run q =
  let input = Buffer.create 4096 in
  let stdin_open = ref true in
  Unix.set_nonblock Unix.stdin;
  let consume_lines () =
    let rec loop () =
      let s = Buffer.contents input in
      match String.index_opt s '\n' with
      | None -> ()
      | Some i ->
          let line = String.sub s 0 i in
          Buffer.clear input; Buffer.add_substring input s (i+1) (String.length s-i-1);
          handle_line q line; loop ()
    in loop ()
  in
  let read_stdin () =
    let b = Bytes.create 8192 in
    try
      let n = Unix.read Unix.stdin b 0 (Bytes.length b) in
      if n = 0 then (
        stdin_open := false;
        if Buffer.length input > 0 then (let s = Buffer.contents input in Buffer.clear input; handle_line q s);
        q.shutting_down <- true; q.paused <- false; schedule q
      ) else (Buffer.add_subbytes input b 0 n; consume_lines ())
    with Unix.Unix_error ((Unix.EAGAIN | Unix.EWOULDBLOCK | Unix.EINTR),_,_) -> ()
  in
  while not (finished q) do
    poll q;
    let fds = ref (if !stdin_open then [Unix.stdin] else []) in
    List.iter (fun j -> Option.iter (fun fd -> fds := fd :: !fds) j.out_fd;
                        Option.iter (fun fd -> fds := fd :: !fds) j.err_fd) q.jobs;
    let ready = try let r,_,_ = Unix.select !fds [] [] 0.1 in r
      with Unix.Unix_error (Unix.EINTR,_,_) -> [] in
    List.iter (fun j ->
      (match j.out_fd with Some fd when List.mem fd ready -> drain j true | _ -> ());
      (match j.err_fd with Some fd when List.mem fd ready -> drain j false | _ -> ())) q.jobs;
    if !stdin_open && List.mem Unix.stdin ready then read_stdin ();
    poll q
  done;
  q.emit (summary q)

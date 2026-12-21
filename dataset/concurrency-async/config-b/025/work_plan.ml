open Lwt.Infix

type job = {
  id : string;
  dependencies : string list;
  max_attempts : int;
  retry_delay_s : float;
  run : attempt:int -> inputs:(string * string) list ->
    (string, string) result Lwt.t;
}

type state =
  | Pending
  | Ready
  | Running of { attempt : int }
  | Waiting_retry of { attempt : int; error : string; delay_s : float }
  | Succeeded of { attempt : int; value : string }
  | Failed of { attempt : int; error : string }
  | Blocked of { failed_dependency : string }
  | Cancelled of { attempts : int }

type item = {
  id : string;
  state : state;
  attempts : int;
  result : string option;
  last_error : string option;
}

type transition = {
  sequence : int;
  id : string;
  previous : state;
  current : state;
  attempt : int option;
}

type plan_error =
  | Invalid_max_parallel of int
  | Duplicate_id of string
  | Missing_dependency of { job : string; dependency : string }
  | Invalid_max_attempts of { job : string; value : int }
  | Invalid_retry_delay of { job : string; value : float }
  | Cycle of { unresolved : string list }

let string_of_plan_error = function
  | Invalid_max_parallel n -> Printf.sprintf "max_parallel non positivo: %d" n
  | Duplicate_id id -> "Identificatore duplicato: " ^ id
  | Missing_dependency { job; dependency } ->
      Printf.sprintf "Dipendenza inesistente %S nel lavoro %S" dependency job
  | Invalid_max_attempts { job; value } ->
      Printf.sprintf "max_attempts non positivo per %S: %d" job value
  | Invalid_retry_delay { job; value } ->
      Printf.sprintf "retry_delay_s non valido per %S: %g" job value
  | Cycle { unresolved } ->
      "Ciclo nel piano; nodi non risolti: " ^ String.concat ", " unresolved

let string_of_state = function
  | Pending -> "Pending"
  | Ready -> "Ready"
  | Running { attempt } -> Printf.sprintf "Running(%d)" attempt
  | Waiting_retry { attempt; error; delay_s } ->
      Printf.sprintf "Waiting_retry(%d, %S, %gs)" attempt error delay_s
  | Succeeded { attempt; value } ->
      Printf.sprintf "Succeeded(%d, %S)" attempt value
  | Failed { attempt; error } -> Printf.sprintf "Failed(%d, %S)" attempt error
  | Blocked { failed_dependency } -> Printf.sprintf "Blocked(%S)" failed_dependency
  | Cancelled { attempts } -> Printf.sprintf "Cancelled(%d)" attempts

let terminal = function
  | Succeeded _ | Failed _ | Blocked _ | Cancelled _ -> true
  | Pending | Ready | Running _ | Waiting_retry _ -> false

type node = {
  spec : job;
  deps : int list;
  mutable children : int list;
  mutable state : state;
  mutable attempts : int;
  mutable result : string option;
  mutable last_error : string option;
  mutable stop : (unit -> unit) option;
}

type message =
  | Run_done of int * ((string, string) result, exn) result
  | Retry_done of int * (unit, exn) result

type handle = {
  nodes : node array;
  max_parallel : int;
  on_transition : transition -> unit;
  mutable sequence : int;
  mutable cancel_requested : bool;
  mutable cancel_applied : bool;
  mutable running : int;
  mutable activities : int;
  messages : message Queue.t;
  changed : unit Lwt_condition.t;
  completion : item list Lwt.t;
  resolver : item list Lwt.u;
}

let snapshot h =
  Array.to_list (Array.map (fun n ->
    ({ id = n.spec.id; state = n.state; attempts = n.attempts;
       result = n.result; last_error = n.last_error } : item)) h.nodes)

let cancel h =
  if not h.cancel_requested then begin
    h.cancel_requested <- true;
    Lwt_condition.signal h.changed ()
  end

let await h = Lwt.protected h.completion

let transition h n current =
  if terminal n.state then invalid_arg "Work_plan: transition depuis un état terminal";
  let previous = n.state in
  n.state <- current;
  h.sequence <- h.sequence + 1;
  let attempt = match current with
    | Running { attempt } | Waiting_retry { attempt; _ }
    | Succeeded { attempt; _ } | Failed { attempt; _ } -> Some attempt
    | Cancelled { attempts } when attempts > 0 -> Some attempts
    | _ -> None
  in
  h.on_transition { sequence = h.sequence; id = n.spec.id;
                    previous; current; attempt }

let enqueue h message =
  Queue.add message h.messages;
  Lwt_condition.signal h.changed ()

(* Non cancelliamo il monitor: osserva la vera conclusione dell'operazione,
   inclusi i finalizzatori, prima di accodare il completamento. *)
let watch h n operation make_message =
  h.activities <- h.activities + 1;
  n.stop <- Some (fun () -> Lwt.cancel operation);
  Lwt.on_any operation
    (fun value -> enqueue h (make_message (Ok value)))
    (fun error -> enqueue h (make_message (Error error)))

let block_descendants h root =
  let cause = h.nodes.(root).spec.id in
  let pending = Queue.create () in
  List.iter (fun i -> Queue.add i pending) h.nodes.(root).children;
  while not (Queue.is_empty pending) do
    let i = Queue.take pending in
    let n = h.nodes.(i) in
    if not (terminal n.state) then begin
      transition h n (Blocked { failed_dependency = cause });
      List.iter (fun child -> Queue.add child pending) n.children
    end
  done

let fail h i error =
  let n = h.nodes.(i) in
  n.last_error <- Some error;
  if n.attempts >= n.spec.max_attempts then begin
    transition h n (Failed { attempt = n.attempts; error });
    block_descendants h i
  end else begin
    transition h n (Waiting_retry {
      attempt = n.attempts; error; delay_s = n.spec.retry_delay_s });
    let timer = Lwt.apply Lwt_unix.sleep n.spec.retry_delay_s in
    watch h n timer (fun result -> Retry_done (i, result))
  end

let apply_cancel h =
  h.cancel_applied <- true;
  Array.iter (fun n ->
    if not (terminal n.state) then
      transition h n (Cancelled { attempts = n.attempts })) h.nodes;
  Array.iter (fun n -> match n.stop with
    | None -> ()
    | Some stop -> stop ()) h.nodes

let process_message h = function
  | Run_done (i, outcome) ->
      let n = h.nodes.(i) in
      n.stop <- None;
      h.running <- h.running - 1;
      h.activities <- h.activities - 1;
      if not h.cancel_requested && not (terminal n.state) then begin
        match outcome with
        | Ok (Ok value) ->
            n.result <- Some value;
            transition h n (Succeeded { attempt = n.attempts; value })
        | Ok (Error error) -> fail h i error
        | Error Lwt.Canceled -> cancel h
        | Error exn -> fail h i (Printexc.to_string exn)
      end
  | Retry_done (i, outcome) ->
      let n = h.nodes.(i) in
      n.stop <- None;
      h.activities <- h.activities - 1;
      if not h.cancel_requested && not (terminal n.state) then begin
        match outcome with
        | Ok () -> transition h n Ready
        | Error Lwt.Canceled -> cancel h
        | Error exn ->
            let error = "Attesa retry: " ^ Printexc.to_string exn in
            n.last_error <- Some error;
            transition h n (Failed { attempt = n.attempts; error });
            block_descendants h i
      end

let promote h =
  Array.iter (fun n ->
    match n.state with
    | Pending when List.for_all (fun i ->
        match h.nodes.(i).state with Succeeded _ -> true | _ -> false) n.deps ->
        transition h n Ready
    | _ -> ()) h.nodes

let first_ready h =
  let rec search i =
    if i = Array.length h.nodes then None
    else match h.nodes.(i).state with
      | Ready -> Some i
      | _ -> search (i + 1)
  in
  search 0

let launch h i =
  let n = h.nodes.(i) in
  let inputs = List.map (fun dependency ->
    let parent = h.nodes.(dependency) in
    match parent.state with
    | Succeeded { value; _ } -> parent.spec.id, value
    | _ -> assert false) n.deps in
  n.attempts <- n.attempts + 1;
  h.running <- h.running + 1;
  transition h n (Running { attempt = n.attempts });
  let operation = Lwt.apply
    (fun () -> n.spec.run ~attempt:n.attempts ~inputs) () in
  watch h n operation (fun result -> Run_done (i, result))

let dispatch h =
  let continue = ref true in
  while !continue && not h.cancel_requested && h.running < h.max_parallel do
    match first_ready h with
    | None -> continue := false
    | Some i -> launch h i
  done

let rec coordinate h =
  if h.cancel_requested && not h.cancel_applied then apply_cancel h;
  while not (Queue.is_empty h.messages) do
    process_message h (Queue.take h.messages)
  done;
  if not h.cancel_requested then begin
    promote h;
    dispatch h
  end;
  if h.activities = 0 && Array.for_all (fun n -> terminal n.state) h.nodes then begin
    Lwt.wakeup h.resolver (snapshot h);
    Lwt.return_unit
  end else if not (Queue.is_empty h.messages)
           || (h.cancel_requested && not h.cancel_applied) then
    Lwt.pause () >>= fun () -> coordinate h
  else
    Lwt_condition.wait h.changed >>= fun () -> coordinate h

exception Invalid_plan of plan_error

let validate max_parallel (jobs : job list) =
  let reject error = raise (Invalid_plan error) in
  if max_parallel <= 0 then reject (Invalid_max_parallel max_parallel);
  let specs = Array.of_list jobs in
  let ids = Hashtbl.create (Array.length specs) in
  Array.iteri (fun i (spec : job) ->
    if Hashtbl.mem ids spec.id then reject (Duplicate_id spec.id);
    Hashtbl.add ids spec.id i;
    if spec.max_attempts <= 0 then
      reject (Invalid_max_attempts { job = spec.id; value = spec.max_attempts });
    if not (Float.is_finite spec.retry_delay_s) || spec.retry_delay_s < 0. then
      reject (Invalid_retry_delay { job = spec.id; value = spec.retry_delay_s })) specs;
  let nodes = Array.map (fun (spec : job) ->
    let deps = List.map (fun dependency ->
      match Hashtbl.find_opt ids dependency with
      | Some i -> i
      | None -> reject (Missing_dependency { job = spec.id; dependency }))
      spec.dependencies in
    { spec; deps; children = []; state = Pending; attempts = 0;
      result = None; last_error = None; stop = None }) specs in
  Array.iteri (fun i n ->
    List.iter (fun parent ->
      nodes.(parent).children <- i :: nodes.(parent).children) n.deps) nodes;
  let indegree = Array.map (fun n -> List.length n.deps) nodes in
  let queue = Queue.create () in
  Array.iteri (fun i degree -> if degree = 0 then Queue.add i queue) indegree;
  let visited = ref 0 in
  while not (Queue.is_empty queue) do
    let i = Queue.take queue in
    incr visited;
    List.iter (fun child ->
      indegree.(child) <- indegree.(child) - 1;
      if indegree.(child) = 0 then Queue.add child queue) nodes.(i).children
  done;
  if !visited <> Array.length nodes then begin
    let unresolved = ref [] in
    Array.iteri (fun i n ->
      if indegree.(i) > 0 then unresolved := n.spec.id :: !unresolved) nodes;
    reject (Cycle { unresolved = List.rev !unresolved })
  end;
  nodes

let start ~max_parallel ~on_transition jobs =
  match (try Ok (validate max_parallel jobs) with Invalid_plan e -> Error e) with
  | Error error -> Error error
  | Ok nodes ->
      let completion, resolver = Lwt.wait () in
      let h = {
        nodes; max_parallel; on_transition; sequence = 0;
        cancel_requested = false; cancel_applied = false;
        running = 0; activities = 0; messages = Queue.create ();
        changed = Lwt_condition.create (); completion; resolver;
      } in
      if Array.length nodes = 0 then Lwt.wakeup resolver []
      else Lwt.async (fun () -> Lwt.pause () >>= fun () -> coordinate h);
      Ok h

open Lwt.Infix

type job = {
  id : string;
  dependencies : string list;
  max_attempts : int;
  retry_delay_s : float;
  run : attempt:int -> inputs:(string * string) list -> (string, string) result Lwt.t;
}

type state =
  | Pending
  | Ready
  | Running of int
  | Waiting_retry of { attempt : int; error : string }
  | Succeeded of string
  | Failed of string
  | Blocked of { cause : string }
  | Cancelled

type transition = {
  sequence : int;
  job_id : string;
  previous : state;
  current : state;
  attempt : int option;
}

type entry = {
  id : string;
  state : state;
  attempts_started : int;
  result : string option;
  last_error : string option;
}

type summary = entry list

type node = {
  job : job;
  mutable state : state;
  mutable attempts : int;
  mutable last_error : string option;
  mutable activity : unit Lwt.t option;
}

type handle = {
  nodes : node array;
  by_id : (string, node) Hashtbl.t;
  max_parallel : int;
  on_transition : transition -> unit;
  mutable sequence : int;
  mutable running : int;
  mutable activities : int;
  mutable cancelled : bool;
  mutable finished : bool;
  result : summary Lwt.t;
  result_wakener : summary Lwt.u;
}

let terminal = function
  | Succeeded _ | Failed _ | Blocked _ | Cancelled -> true
  | Pending | Ready | Running _ | Waiting_retry _ -> false

let snapshot h =
  Array.to_list (Array.map (fun n ->
    { id = n.job.id; state = n.state; attempts_started = n.attempts;
      result = (match n.state with Succeeded value -> Some value | _ -> None);
      last_error = n.last_error }) h.nodes)

let await h = Lwt.protected h.result

let change h n ?attempt state =
  let previous = n.state in
  n.state <- state;
  h.sequence <- h.sequence + 1;
  h.on_transition { sequence = h.sequence; job_id = n.job.id;
                    previous; current = state; attempt }

let validate ~max_parallel jobs =
  if max_parallel <= 0 then Error "max_parallel must be positive"
  else
    let table = Hashtbl.create (List.length jobs) in
    let error = ref None in
    let reject message = if !error = None then error := Some message in
    List.iter (fun (j : job) ->
      if Hashtbl.mem table j.id then reject ("duplicate job id: " ^ j.id)
      else Hashtbl.add table j.id j;
      if j.max_attempts <= 0 then reject ("max_attempts must be positive: " ^ j.id);
      if not (j.retry_delay_s >= 0.) || not (Float.is_finite j.retry_delay_s) then
        reject ("retry_delay_s must be finite and nonnegative: " ^ j.id)
    ) jobs;
    List.iter (fun (j : job) ->
      List.iter (fun dep ->
        if not (Hashtbl.mem table dep) then
          reject ("unknown dependency " ^ dep ^ " for job " ^ j.id)
      ) j.dependencies
    ) jobs;
    (match !error with
     | Some message -> Error message
     | None ->
       let colors = Hashtbl.create (List.length jobs) in
       let rec visit id =
         match Hashtbl.find_opt colors id with
         | Some 1 -> reject ("dependency cycle involving: " ^ id)
         | Some 2 -> ()
         | _ ->
           Hashtbl.replace colors id 1;
           let j = Hashtbl.find table id in
           List.iter visit j.dependencies;
           Hashtbl.replace colors id 2
       in
       List.iter (fun (j : job) -> visit j.id) jobs;
       match !error with Some message -> Error message | None -> Ok ())

let maybe_finish h =
  if not h.finished && h.activities = 0 &&
     Array.for_all (fun n -> terminal n.state) h.nodes then begin
    h.finished <- true;
    Lwt.wakeup_later h.result_wakener (snapshot h)
  end

(* A task remains counted until its promise, including cancellation cleanup,
   resolves. Its completion handler is the only place that releases its slot. *)
let rec drive h =
  if not h.cancelled then begin
    Array.iter (fun n ->
      if n.state = Pending then begin
        let deps = List.map (Hashtbl.find h.by_id) n.job.dependencies in
        match List.find_opt (fun d -> match d.state with
          | Failed _ | Blocked _ | Cancelled -> true | _ -> false) deps with
        | Some d ->
          let cause = match d.state with Blocked { cause } -> cause | _ -> d.job.id in
          change h n (Blocked { cause })
        | None ->
          if List.for_all (fun d -> match d.state with Succeeded _ -> true | _ -> false) deps
          then change h n Ready
      end
    ) h.nodes;
    (* Repeat propagation so descendants are blocked even when they precede
       their failed dependency in plan order. *)
    let needs_propagation = Array.exists (fun n ->
      n.state = Pending && List.exists (fun id ->
        match (Hashtbl.find h.by_id id).state with
        | Failed _ | Blocked _ | Cancelled -> true | _ -> false
      ) n.job.dependencies) h.nodes in
    if needs_propagation then drive h
    else begin
      while h.running < h.max_parallel &&
            Array.exists (fun n -> n.state = Ready) h.nodes do
        let n = Array.find_opt (fun n -> n.state = Ready) h.nodes |> Option.get in
        launch h n
      done;
      maybe_finish h
    end
  end else maybe_finish h

and launch h n =
  n.attempts <- n.attempts + 1;
  let attempt = n.attempts in
  h.running <- h.running + 1;
  h.activities <- h.activities + 1;
  change h n ~attempt (Running attempt);
  let inputs = List.map (fun id ->
    match (Hashtbl.find h.by_id id).state with
    | Succeeded value -> (id, value)
    | _ -> assert false) n.job.dependencies in
  (* The pause ensures that activity is installed before user code executes. *)
  let task =
    Lwt.pause () >>= fun () ->
    Lwt.catch
      (fun () -> n.job.run ~attempt ~inputs)
      (function Lwt.Canceled -> Lwt.fail Lwt.Canceled
        | exn -> Lwt.return (Error (Printexc.to_string exn)))
  in
  let task_done =
    Lwt.try_bind (fun () -> task)
      (fun outcome ->
        if not h.cancelled then begin
          match outcome with
          | Ok value -> change h n ~attempt (Succeeded value)
          | Error error ->
            n.last_error <- Some error;
            if attempt >= n.job.max_attempts then change h n ~attempt (Failed error)
            else begin
              change h n ~attempt (Waiting_retry { attempt; error });
              schedule_retry h n attempt
            end
        end;
        Lwt.return_unit)
      (fun exn ->
        if not h.cancelled then begin
          let error = Printexc.to_string exn in
          n.last_error <- Some error;
          if attempt >= n.job.max_attempts then change h n ~attempt (Failed error)
          else begin
            change h n ~attempt (Waiting_retry { attempt; error });
            schedule_retry h n attempt
          end
        end;
        Lwt.return_unit)
  in
  n.activity <- Some task;
  Lwt.on_any task_done
    (fun () ->
      (* A retry timer may already have replaced the running activity. *)
      (match n.activity with Some p when p == task -> n.activity <- None | _ -> ());
      h.running <- h.running - 1;
      h.activities <- h.activities - 1;
      drive h)
    (fun _ -> assert false)

and schedule_retry h n attempt =
  h.activities <- h.activities + 1;
  let timer = Lwt_unix.sleep n.job.retry_delay_s in
  n.activity <- Some timer;
  Lwt.on_any timer
    (fun () ->
      (match n.activity with Some p when p == timer -> n.activity <- None | _ -> ());
      h.activities <- h.activities - 1;
      if not h.cancelled then change h n ~attempt Ready;
      drive h)
    (fun _ ->
      (match n.activity with Some p when p == timer -> n.activity <- None | _ -> ());
      h.activities <- h.activities - 1;
      drive h)

let cancel h =
  if not h.cancelled && not h.finished then begin
    h.cancelled <- true;
    Array.iter (fun n ->
      if not (terminal n.state) then begin
        let attempt = match n.state with
          | Running a -> Some a
          | Waiting_retry { attempt; _ } -> Some attempt
          | _ -> None in
        change h n ?attempt Cancelled
      end
    ) h.nodes;
    Array.iter (fun n -> Option.iter Lwt.cancel n.activity) h.nodes;
    maybe_finish h
  end

let start ~max_parallel ~on_transition jobs =
  match validate ~max_parallel jobs with
  | Error message -> Error message
  | Ok () ->
    let nodes = Array.of_list (List.map (fun job ->
      { job; state = Pending; attempts = 0; last_error = None; activity = None }) jobs) in
    let by_id = Hashtbl.create (Array.length nodes) in
    Array.iter (fun n -> Hashtbl.add by_id n.job.id n) nodes;
    let result, result_wakener = Lwt.wait () in
    let h = { nodes; by_id; max_parallel; on_transition; sequence = 0;
              running = 0; activities = 0; cancelled = false; finished = false;
              result; result_wakener } in
    drive h;
    Ok h

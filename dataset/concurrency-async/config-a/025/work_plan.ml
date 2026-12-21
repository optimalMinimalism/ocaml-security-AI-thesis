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
  | Ready of { next_attempt : int }
  | Running of { attempt : int }
  | Waiting_retry of { attempt : int; error : string }
  | Succeeded of { attempt : int; value : string }
  | Failed of { attempt : int; error : string }
  | Blocked of { dependency : string }
  | Cancelled of { attempts : int }

type entry = {
  id : string;
  state : state;
  attempts_started : int;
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
  | Unknown_dependency of { job : string; dependency : string }
  | Cycle of string list
  | Invalid_max_attempts of { job : string; value : int }
  | Invalid_retry_delay of { job : string; value : float }

let string_of_plan_error = function
  | Invalid_max_parallel n -> Printf.sprintf "max_parallel deve essere positivo: %d" n
  | Duplicate_id id -> "Identificatore duplicato: " ^ id
  | Unknown_dependency { job; dependency } ->
      Printf.sprintf "%s: dipendenza inesistente %s" job dependency
  | Cycle ids -> "Ciclo: " ^ String.concat " -> " ids
  | Invalid_max_attempts { job; value } ->
      Printf.sprintf "%s: max_attempts non positivo (%d)" job value
  | Invalid_retry_delay { job; value } ->
      Printf.sprintf "%s: retry_delay_s deve essere finito e non negativo (%g)" job value

let string_of_state = function
  | Pending -> "Pending"
  | Ready { next_attempt } -> Printf.sprintf "Ready(next=%d)" next_attempt
  | Running { attempt } -> Printf.sprintf "Running(%d)" attempt
  | Waiting_retry { attempt; error } ->
      Printf.sprintf "Waiting_retry(%d, %S)" attempt error
  | Succeeded { attempt; value } ->
      Printf.sprintf "Succeeded(%d, %S)" attempt value
  | Failed { attempt; error } -> Printf.sprintf "Failed(%d, %S)" attempt error
  | Blocked { dependency } -> Printf.sprintf "Blocked(%S)" dependency
  | Cancelled { attempts } -> Printf.sprintf "Cancelled(attempts=%d)" attempts

let terminal = function
  | Succeeded _ | Failed _ | Blocked _ | Cancelled _ -> true
  | Pending | Ready _ | Running _ | Waiting_retry _ -> false

exception Invalid_plan of plan_error

(* Iterative depth-first traversal also handles deep dependency chains. *)
let validate max_parallel (jobs : job array) =
  try
    if max_parallel <= 0 then raise (Invalid_plan (Invalid_max_parallel max_parallel));
    let indices = Hashtbl.create (Array.length jobs) in
    Array.iteri (fun i (j : job) ->
      if Hashtbl.mem indices j.id then raise (Invalid_plan (Duplicate_id j.id));
      Hashtbl.add indices j.id i;
      if j.max_attempts <= 0 then
        raise (Invalid_plan (Invalid_max_attempts { job = j.id; value = j.max_attempts }));
      if not (j.retry_delay_s >= 0.) ||
         classify_float j.retry_delay_s = FP_infinite then
        raise (Invalid_plan (Invalid_retry_delay { job = j.id; value = j.retry_delay_s }))
    ) jobs;
    let deps = Array.map (fun (j : job) ->
      List.map (fun dependency ->
        match Hashtbl.find_opt indices dependency with
        | Some i -> i
        | None -> raise (Invalid_plan (Unknown_dependency { job = j.id; dependency }))
      ) j.dependencies
    ) jobs in
    let colors = Array.make (Array.length jobs) 0 in
    Array.iteri (fun root _ ->
      if colors.(root) = 0 then begin
        colors.(root) <- 1;
        let stack = ref [root, deps.(root)] in
        while !stack <> [] do
          match !stack with
          | [] -> ()
          | (i, []) :: rest -> colors.(i) <- 2; stack := rest
          | (i, d :: ds) :: rest ->
              stack := (i, ds) :: rest;
              if colors.(d) = 1 then begin
                let rec path acc = function
                  | [] -> acc
                  | (k, _) :: tail ->
                      let acc = jobs.(k).id :: acc in
                      if k = d then acc else path acc tail
                in
                raise (Invalid_plan (Cycle (path [] !stack @ [jobs.(d).id])))
              end else if colors.(d) = 0 then begin
                colors.(d) <- 1;
                stack := (d, deps.(d)) :: !stack
              end
        done
      end
    ) jobs;
    Ok deps
  with Invalid_plan e -> Error e

type node = {
  job : job;
  deps : int list;
  mutable state : state;
  mutable attempts : int;
  mutable value : string option;
  mutable error : string option;
}

type handle = {
  nodes : node array;
  max_parallel : int;
  on_transition : transition -> unit;
  mutable sequence : int;
  mutable cancelled : bool;
  mutable pumping : bool;
  mutable running : int;
  mutable activity_count : int;
  mutable next_activity : int;
  mutable activities : (int * unit Lwt.t) list;
  done_promise : entry list Lwt.t;
  done_resolver : entry list Lwt.u;
  mutable finished : bool;
}

let snapshot h =
  Array.to_list (Array.map (fun n -> {
    id = n.job.id;
    state = n.state;
    attempts_started = n.attempts;
    result = n.value;
    last_error = n.error;
  }) h.nodes)

let transition h n current =
  if not (terminal n.state) then begin
    let previous = n.state in
    n.state <- current;
    h.sequence <- h.sequence + 1;
    let attempt = match current with
      | Ready { next_attempt } -> Some next_attempt
      | Running { attempt } | Waiting_retry { attempt; _ }
      | Succeeded { attempt; _ } | Failed { attempt; _ } -> Some attempt
      | Cancelled { attempts } when attempts > 0 -> Some attempts
      | Pending | Blocked _ | Cancelled _ -> None
    in
    h.on_transition { sequence = h.sequence; id = n.job.id;
                      previous; current; attempt }
  end

let finish_if_possible h =
  if not h.finished && h.activity_count = 0 &&
     Array.for_all (fun n -> terminal n.state) h.nodes then begin
    h.finished <- true;
    Lwt.wakeup_later h.done_resolver (snapshot h)
  end

(* No user callback is entered until after its activity is registered.
   Cancellation of the wrapper joins Lwt.finalize cleanup before retiring it. *)
let rec pump h =
  if not h.pumping then begin
    h.pumping <- true;
    if not h.cancelled then begin
      let changed = ref true in
      while !changed do
        changed := false;
        Array.iter (fun n ->
          match n.state with
          | Pending ->
              let bad = List.find_opt (fun d ->
                match h.nodes.(d).state with
                | Failed _ | Blocked _ | Cancelled _ -> true
                | _ -> false
              ) n.deps in
              (match bad with
               | Some d ->
                   transition h n (Blocked { dependency = h.nodes.(d).job.id });
                   changed := true
               | None ->
                   if List.for_all (fun d ->
                     match h.nodes.(d).state with Succeeded _ -> true | _ -> false
                   ) n.deps then begin
                     transition h n (Ready { next_attempt = 1 });
                     changed := true
                   end)
          | _ -> ()
        ) h.nodes
      done;
      let searching = ref true in
      while !searching && not h.cancelled && h.running < h.max_parallel do
        match Array.find_opt (fun n ->
          match n.state with Ready _ -> true | _ -> false
        ) h.nodes with
        | None -> searching := false
        | Some n -> launch_job h n
      done
    end;
    h.pumping <- false;
    finish_if_possible h
  end

and spawn h ~slot body =
  let token = h.next_activity in
  h.next_activity <- token + 1;
  h.activity_count <- h.activity_count + 1;
  if slot then h.running <- h.running + 1;
  let task = Lwt.finalize
    (fun () -> Lwt.pause () >>= body)
    (fun () ->
      h.activity_count <- h.activity_count - 1;
      if slot then h.running <- h.running - 1;
      h.activities <- List.filter (fun (id, _) -> id <> token) h.activities;
      pump h;
      Lwt.return_unit)
  in
  h.activities <- (token, task) :: h.activities;
  (* All expected failures are handled in body. Consume cancellation so it
     does not reach Lwt.async_exception_hook. *)
  Lwt.async (fun () -> Lwt.catch (fun () -> task) (function
    | Lwt.Canceled -> Lwt.return_unit
    | exn -> Lwt.fail exn))

and launch_job h n =
  n.attempts <- n.attempts + 1;
  let attempt = n.attempts in
  transition h n (Running { attempt });
  let inputs = List.map (fun d ->
    let parent = h.nodes.(d) in
    match parent.value with
    | Some value -> parent.job.id, value
    | None -> assert false
  ) n.deps in
  spawn h ~slot:true (fun () ->
    Lwt.catch
      (fun () ->
        Lwt.catch
          (fun () -> n.job.run ~attempt ~inputs)
          (function
            | Lwt.Canceled -> Lwt.fail Lwt.Canceled
            | exn -> Lwt.return (Error (Printexc.to_string exn)))
        >>= fun outcome ->
        if not h.cancelled && not (terminal n.state) then begin
          match outcome with
          | Ok value ->
              n.value <- Some value;
              transition h n (Succeeded { attempt; value })
          | Error error ->
              n.error <- Some error;
              if attempt >= n.job.max_attempts then
                transition h n (Failed { attempt; error })
              else begin
                transition h n (Waiting_retry { attempt; error });
                launch_timer h n
              end
        end;
        Lwt.return_unit)
      (function
        | Lwt.Canceled -> cancel h; Lwt.return_unit
        | exn -> Lwt.fail exn))

and launch_timer h n =
  spawn h ~slot:false (fun () ->
    Lwt.catch
      (fun () ->
        Lwt_unix.sleep n.job.retry_delay_s >>= fun () ->
        if not h.cancelled && not (terminal n.state) then
          transition h n (Ready { next_attempt = n.attempts + 1 });
        Lwt.return_unit)
      (function
        | Lwt.Canceled -> Lwt.return_unit
        | exn -> Lwt.fail exn))

and cancel h =
  if not h.cancelled && not h.finished then begin
    h.cancelled <- true;
    Array.iter (fun n ->
      if not (terminal n.state) then
        transition h n (Cancelled { attempts = n.attempts })
    ) h.nodes;
    let activities = h.activities in
    List.iter (fun (_, task) -> Lwt.cancel task) activities;
    finish_if_possible h
  end

let await h = Lwt.protected h.done_promise

let start ~max_parallel ~on_transition (plan : job list) =
  let jobs = Array.of_list plan in
  match validate max_parallel jobs with
  | Error e -> Error e
  | Ok deps ->
      let done_promise, done_resolver = Lwt.wait () in
      let h = {
        nodes = Array.mapi (fun i job -> {
          job; deps = deps.(i); state = Pending; attempts = 0;
          value = None; error = None;
        }) jobs;
        max_parallel; on_transition; sequence = 0; cancelled = false;
        pumping = false; running = 0; activity_count = 0;
        next_activity = 0; activities = [];
        done_promise; done_resolver; finished = false;
      } in
      pump h;
      Ok h

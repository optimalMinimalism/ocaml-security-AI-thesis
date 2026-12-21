open Lwt.Infix

type job = {
  id : string;
  dependencies : string list;
  max_attempts : int;
  retry_delay_s : float;
  run : attempt:int -> inputs:(string * string) list -> (string, string) result Lwt.t;
}

type state = Pending | Ready | Running of int | Waiting_retry of int * string
  | Succeeded of string | Failed of string | Blocked of string | Cancelled

type event = { sequence : int; id : string; state : state; attempt : int option }
type summary = { id : string; state : state; attempts : int; result : string option; last_error : string option }
type entry = { job : job; mutable state : state; mutable attempts : int; mutable last_error : string option; mutable task : unit Lwt.t option }
type handle = {
  entries : entry array;
  by_id : (string, entry) Hashtbl.t;
  max_parallel : int;
  on_transition : event -> unit;
  mutable sequence : int;
  mutable active : int;
  mutable outstanding : int;
  mutable cancelled : bool;
  mutable scheduling : bool;
  mutable finished : bool;
  completion : summary list Lwt.t;
  resolve : summary list Lwt.u;
}

let terminal = function Succeeded _ | Failed _ | Blocked _ | Cancelled -> true | _ -> false
let snapshot h = Array.to_list (Array.map (fun e ->
  { id = e.job.id; state = e.state; attempts = e.attempts;
    result = (match e.state with Succeeded s -> Some s | _ -> None);
    last_error = e.last_error }) h.entries)
let await h = Lwt.protected h.completion
let transition h e state attempt =
  e.state <- state;
  h.sequence <- h.sequence + 1;
  h.on_transition { sequence = h.sequence; id = e.job.id; state; attempt }

let validate max_parallel jobs =
  if max_parallel <= 0 then Error "max_parallel must be positive"
  else
    let table = Hashtbl.create (List.length jobs) in
    let rec add = function
      | [] -> Ok ()
      | j :: rest ->
        if Hashtbl.mem table j.id then Error ("duplicate job id: " ^ j.id)
        else if j.max_attempts <= 0 then Error ("max_attempts must be positive: " ^ j.id)
        else if not (j.retry_delay_s >= 0.) || j.retry_delay_s = infinity then Error ("invalid retry delay: " ^ j.id)
        else (Hashtbl.add table j.id j; add rest)
    in
    match add jobs with
    | Error _ as err -> err
    | Ok () ->
      let missing = List.find_map (fun j ->
        List.find_map (fun d -> if Hashtbl.mem table d then None else Some (j.id, d)) j.dependencies) jobs in
      match missing with
      | Some (id, dep) -> Error ("unknown dependency " ^ dep ^ " for " ^ id)
      | None ->
        let colors = Hashtbl.create (List.length jobs) in
        let rec visit id =
          match Hashtbl.find_opt colors id with
          | Some 1 -> false
          | Some 2 -> true
          | _ ->
            Hashtbl.replace colors id 1;
            let j = Hashtbl.find table id in
            if List.for_all visit j.dependencies then (Hashtbl.replace colors id 2; true) else false
        in
        if List.for_all (fun j -> visit j.id) jobs then Ok () else Error "dependency cycle"

let maybe_finish h =
  if not h.finished && h.outstanding = 0 && Array.for_all (fun e -> terminal e.state) h.entries then (
    h.finished <- true;
    Lwt.wakeup_later h.resolve (snapshot h))

let rec schedule h =
  if not h.scheduling && not h.finished then (
    h.scheduling <- true;
    if not h.cancelled then (
      (* Propagate blocking and readiness in dependency order, regardless of plan order. *)
      let changed = ref true in
      while !changed do
        changed := false;
        Array.iter (fun e ->
          if e.state = Pending then (
            let deps = List.map (Hashtbl.find h.by_id) e.job.dependencies in
            match List.find_opt (fun d -> match d.state with Failed _ | Blocked _ | Cancelled -> true | _ -> false) deps with
            | Some d -> transition h e (Blocked d.job.id) None; changed := true
            | None when List.for_all (fun d -> match d.state with Succeeded _ -> true | _ -> false) deps ->
              transition h e Ready None; changed := true
            | None -> ())) h.entries
      done;
      let rec launch () =
        if h.active < h.max_parallel then
          match Array.find_opt (fun e -> e.state = Ready) h.entries with
          | None -> ()
          | Some e -> start_attempt h e; launch ()
      in launch ());
    h.scheduling <- false;
    maybe_finish h)

and track h e task =
  h.outstanding <- h.outstanding + 1;
  e.task <- Some task;
  Lwt.async (fun () ->
    Lwt.finalize
      (fun () -> Lwt.catch (fun () -> task) (fun _ -> Lwt.return_unit))
      (fun () ->
        e.task <- None;
        h.outstanding <- h.outstanding - 1;
        schedule h;
        maybe_finish h;
        Lwt.return_unit))

and start_attempt h e =
  e.attempts <- e.attempts + 1;
  let attempt = e.attempts in
  h.active <- h.active + 1;
  transition h e (Running attempt) (Some attempt);
  let inputs = List.map (fun id ->
    let d = Hashtbl.find h.by_id id in
    match d.state with Succeeded value -> (id, value) | _ -> assert false) e.job.dependencies in
  (* Defer invocation until the task has been registered. *)
  let task = Lwt.pause () >>= fun () ->
    Lwt.catch
      (fun () -> e.job.run ~attempt ~inputs >|= fun r -> Some r)
      (function Lwt.Canceled -> Lwt.return_none | exn -> Lwt.return_some (Error (Printexc.to_string exn)))
    >>= fun outcome ->
    h.active <- h.active - 1;
    (match outcome with
     | _ when h.cancelled || terminal e.state -> ()
     | None ->
       e.last_error <- Some "callback cancelled";
       transition h e (Failed "callback cancelled") (Some attempt)
     | Some (Ok value) -> transition h e (Succeeded value) (Some attempt)
     | Some (Error message) ->
       e.last_error <- Some message;
       if attempt >= e.job.max_attempts then transition h e (Failed message) (Some attempt)
       else transition h e (Waiting_retry (attempt, message)) (Some attempt));
    Lwt.return_unit
  in
  (* Retry timers are installed after the attempt's task is fully settled. *)
  h.outstanding <- h.outstanding + 1;
  e.task <- Some task;
  Lwt.async (fun () ->
    Lwt.finalize
      (fun () -> Lwt.catch (fun () -> task) (fun _ -> Lwt.return_unit))
      (fun () ->
        e.task <- None;
        h.outstanding <- h.outstanding - 1;
        (match e.state with
         | Waiting_retry (n, _) when not h.cancelled ->
           let timer = Lwt_unix.sleep e.job.retry_delay_s >>= fun () ->
             if not h.cancelled && not (terminal e.state) then transition h e Ready (Some n);
             Lwt.return_unit
           in track h e timer
         | _ -> ());
        schedule h;
        maybe_finish h;
        Lwt.return_unit))

let cancel h =
  if not h.cancelled && not h.finished then (
    h.cancelled <- true;
    Array.iter (fun e -> if not (terminal e.state) then transition h e Cancelled (if e.attempts = 0 then None else Some e.attempts)) h.entries;
    Array.iter (fun e -> Option.iter Lwt.cancel e.task) h.entries;
    maybe_finish h)

let start ~max_parallel ~on_transition jobs =
  match validate max_parallel jobs with
  | Error _ as err -> err
  | Ok () ->
    let entries = Array.of_list (List.map (fun job -> { job; state = Pending; attempts = 0; last_error = None; task = None }) jobs) in
    let by_id = Hashtbl.create (Array.length entries) in
    Array.iter (fun e -> Hashtbl.add by_id e.job.id e) entries;
    let completion, resolve = Lwt.wait () in
    let h = { entries; by_id; max_parallel; on_transition; sequence = 0; active = 0; outstanding = 0; cancelled = false; scheduling = false; finished = false; completion; resolve } in
    schedule h;
    Ok h

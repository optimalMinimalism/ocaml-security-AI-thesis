type item = { id : string; source : string }

type phase = Preparing | Paused | Stopping | Publishing | Finished

type item_state =
  | Pending
  | Running of { attempt : int }
  | Waiting_retry of { attempts : int; last_error : string }
  | Ready of string
  | Failed of string
  | Skipped

type outcome =
  | Publication_succeeded
  | Preparation_failed of string * string
  | Cancelled
  | Publication_failed of string

type snapshot = {
  phase : phase;
  items : (string * item_state) list;
}

type report = {
  outcome : outcome;
  published_reference : string option;
  items : (string * item_state) list;
}

type entry = {
  item : item;
  mutable state : item_state;
  mutable retry_ready : bool;
  mutable timer : unit Lwt.t option;
}

type t = {
  entries : entry array;
  parallelism : int;
  max_attempts : int;
  retry_delay : float;
  prepare : item -> string Lwt.t;
  publish : (string * string) list -> string Lwt.t;
  mutable phase : phase;
  mutable active : int;
  mutable stop_reason : outcome option;
  mutable pumping : bool;
  mutable dirty : bool;
  result : report Lwt.t;
  resolver : report Lwt.u;
}

let states t =
  Array.to_list (Array.map (fun e -> (e.item.id, e.state)) t.entries)

let snapshot t : snapshot = { phase = t.phase; items = states t }
let await t = t.result

let finish t outcome published_reference =
  if t.phase <> Finished then begin
    t.phase <- Finished;
    let report : report = { outcome; published_reference; items = states t } in
    Lwt.wakeup_later t.resolver report
  end

(* Establish the stop reason and all states before cancelling timers: cancelling
   a timer can synchronously invoke its registered failure handler. *)
let begin_stop t reason =
  match t.phase with
  | Publishing | Finished | Stopping -> ()
  | Preparing | Paused ->
      t.stop_reason <- Some reason;
      t.phase <- Stopping;
      let timers = ref [] in
      Array.iter (fun e ->
        (match e.state with
         | Pending | Waiting_retry _ -> e.state <- Skipped
         | Running _ | Ready _ | Failed _ | Skipped -> ());
        e.retry_ready <- false;
        (match e.timer with
         | None -> ()
         | Some timer -> timers := timer :: !timers);
        e.timer <- None
      ) t.entries;
      List.iter Lwt.cancel !timers

let safe_call f = Lwt.catch f Lwt.fail

let rec pump t =
  t.dirty <- true;
  if not t.pumping then begin
    t.pumping <- true;
    while t.dirty do
      t.dirty <- false;
      step t
    done;
    t.pumping <- false
  end

and step t =
  match t.phase with
  | Finished | Publishing | Paused -> ()
  | Stopping ->
      if t.active = 0 then
        (match t.stop_reason with
         | Some reason -> finish t reason None
         | None -> assert false)
  | Preparing ->
      (* Scan from zero on every admission, including retries. *)
      let rec next i =
        if i = Array.length t.entries then None
        else
          let e = t.entries.(i) in
          match e.state with
          | Pending -> Some e
          | Waiting_retry _ when e.retry_ready -> Some e
          | _ -> next (i + 1)
      in
      let admitting = ref true in
      while !admitting && t.phase = Preparing && t.active < t.parallelism do
        match next 0 with
        | None -> admitting := false
        | Some e -> launch t e
      done;
      if t.phase = Preparing && t.active = 0 &&
         Array.for_all (fun e -> match e.state with Ready _ -> true | _ -> false)
           t.entries
      then start_publication t

and launch t e =
  let attempt =
    match e.state with
    | Pending -> 1
    | Waiting_retry { attempts; _ } -> attempts + 1
    | _ -> assert false
  in
  e.retry_ready <- false;
  e.state <- Running { attempt };
  t.active <- t.active + 1;
  let promise = safe_call (fun () -> t.prepare e.item) in
  Lwt.on_any promise
    (fun artifact ->
      t.active <- t.active - 1;
      e.state <- Ready artifact;
      pump t)
    (fun exn ->
      let error = Printexc.to_string exn in
      t.active <- t.active - 1;
      if t.phase = Stopping then e.state <- Failed error
      else if attempt >= t.max_attempts then begin
        e.state <- Failed error;
        begin_stop t (Preparation_failed (e.item.id, error))
      end else begin
        e.state <- Waiting_retry { attempts = attempt; last_error = error };
        let timer = Lwt_unix.sleep t.retry_delay in
        e.timer <- Some timer;
        Lwt.on_any timer
          (fun () ->
            e.timer <- None;
            (match e.state with
             | Waiting_retry _ -> e.retry_ready <- true
             | _ -> ());
            pump t)
          (fun _ -> ())
      end;
      pump t)

and start_publication t =
  let artifacts = Array.to_list (Array.map (fun e ->
    match e.state with
    | Ready artifact -> (e.item.id, artifact)
    | _ -> assert false
  ) t.entries) in
  (* Commit before invoking user code, including synchronous callbacks. *)
  t.phase <- Publishing;
  let promise = safe_call (fun () -> t.publish artifacts) in
  Lwt.on_any promise
    (fun reference -> finish t Publication_succeeded (Some reference))
    (fun exn -> finish t (Publication_failed (Printexc.to_string exn)) None)

let pause t =
  match t.phase with
  | Preparing -> t.phase <- Paused
  | Paused | Stopping | Publishing | Finished -> ()

let resume t =
  match t.phase with
  | Paused -> t.phase <- Preparing; pump t
  | Preparing | Stopping | Publishing | Finished -> ()

let cancel t =
  match t.phase with
  | Preparing | Paused -> begin_stop t Cancelled; pump t
  | Stopping | Publishing | Finished -> ()

let start ~parallelism ~max_attempts ~retry_delay ~prepare ~publish items =
  if parallelism <= 0 then invalid_arg "Export_session.start: parallelism";
  if max_attempts <= 0 then invalid_arg "Export_session.start: max_attempts";
  if not (Float.is_finite retry_delay) || retry_delay < 0. then
    invalid_arg "Export_session.start: retry_delay";
  let seen = Hashtbl.create 16 in
  List.iter (fun item ->
    if Hashtbl.mem seen item.id then
      invalid_arg "Export_session.start: duplicate identifier";
    Hashtbl.add seen item.id ()
  ) items;
  let result, resolver = Lwt.wait () in
  let t = {
    entries = Array.of_list (List.map (fun item ->
      { item; state = Pending; retry_ready = false; timer = None }
    ) items);
    parallelism; max_attempts; retry_delay; prepare; publish;
    phase = Preparing; active = 0; stop_reason = None;
    pumping = false; dirty = false; result; resolver;
  } in
  pump t;
  t

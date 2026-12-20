type item = { id : string; source : string }

type phase = Preparing | Paused | Stopping | Publishing | Finished

type item_state =
  | Pending
  | Running of { attempt : int }
  | Waiting_retry of { attempts : int; last_error : string }
  | Ready of string
  | Failed of string
  | Skipped

type item_snapshot = { item : item; state : item_state }
type snapshot = { phase : phase; items : item_snapshot list }

type outcome =
  | Publication_succeeded
  | Preparation_failed of { id : string; error : string }
  | Cancelled
  | Publication_failed of string

type report = {
  outcome : outcome;
  published_reference : string option;
  items : item_snapshot list;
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
  mutable pump_again : bool;
  result : report Lwt.t;
  resolver : report Lwt.u;
}

let item_snapshots t : item_snapshot list =
  Array.to_list
    (Array.map (fun (e : entry) -> { item = e.item; state = e.state }) t.entries)

let snapshot t : snapshot = { phase = t.phase; items = item_snapshots t }
let await t = t.result

let finish t outcome published_reference =
  if t.phase <> Finished then begin
    t.phase <- Finished;
    let report = { outcome; published_reference; items = item_snapshots t } in
    Lwt.wakeup_later t.resolver report
  end

let stop t reason =
  match t.phase with
  | Publishing | Finished | Stopping -> ()
  | Preparing | Paused ->
      (* Store the winning event before touching timers. *)
      t.stop_reason <- Some reason;
      t.phase <- Stopping;
      Array.iter
        (fun e ->
          match e.state with
          | Pending | Waiting_retry _ ->
              e.state <- Skipped;
              e.retry_ready <- false;
              let timer = e.timer in
              e.timer <- None;
              Option.iter Lwt.cancel timer
          | Running _ | Ready _ | Failed _ | Skipped -> ())
        t.entries

let next_ready t =
  let rec search i =
    if i = Array.length t.entries then None
    else
      let e = t.entries.(i) in
      match e.state with
      | Pending -> Some (e, 1)
      | Waiting_retry { attempts; _ } when e.retry_ready ->
          Some (e, attempts + 1)
      | _ -> search (i + 1)
  in
  search 0

let all_ready t =
  Array.for_all (fun e -> match e.state with Ready _ -> true | _ -> false)
    t.entries

(* The trampoline prevents immediate Lwt callbacks from recursively scheduling
   work. Every scheduling decision rescans entries in input order. *)
let rec pump t =
  if t.pumping then t.pump_again <- true
  else begin
    t.pumping <- true;
    Fun.protect
      ~finally:(fun () -> t.pumping <- false)
      (fun () ->
        t.pump_again <- true;
        while t.pump_again do
          t.pump_again <- false;
          match t.phase with
          | Preparing ->
              fill_slots t;
              if t.phase = Preparing && t.active = 0 && all_ready t then
                begin_publish t
          | Stopping ->
              if t.active = 0 then
                (match t.stop_reason with
                 | Some reason -> finish t reason None
                 | None -> assert false)
          | Paused | Publishing | Finished -> ()
        done)
  end

and fill_slots t =
  let keep_going = ref true in
  while !keep_going && t.phase = Preparing && t.active < t.parallelism do
    match next_ready t with
    | None -> keep_going := false
    | Some (e, attempt) -> launch t e attempt
  done

and launch t e attempt =
  e.retry_ready <- false;
  e.timer <- None;
  e.state <- Running { attempt };
  t.active <- t.active + 1;
  (* Establish Running and occupy the slot before invoking user code. *)
  let work =
    Lwt.catch (fun () -> t.prepare e.item) (fun exn -> Lwt.fail exn)
  in
  Lwt.on_any work
    (fun artifact ->
      t.active <- t.active - 1;
      e.state <- Ready artifact;
      pump t)
    (fun exn ->
      t.active <- t.active - 1;
      let error = Printexc.to_string exn in
      if t.phase = Stopping then e.state <- Failed error
      else if attempt >= t.max_attempts then begin
        e.state <- Failed error;
        stop t (Preparation_failed { id = e.item.id; error })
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

and begin_publish t =
  let artifacts =
    Array.to_list
      (Array.map
         (fun e ->
           match e.state with
           | Ready artifact -> (e.item.id, artifact)
           | _ -> assert false)
         t.entries)
  in
  (* Commands invoked even from inside publish now have no effect. *)
  t.phase <- Publishing;
  let work =
    Lwt.catch (fun () -> t.publish artifacts) (fun exn -> Lwt.fail exn)
  in
  Lwt.on_any work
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
  stop t Cancelled;
  pump t

let start ~parallelism ~max_attempts ~retry_delay ~prepare ~publish items =
  if parallelism <= 0 then invalid_arg "Export_session: parallelism must be positive";
  if max_attempts <= 0 then invalid_arg "Export_session: max_attempts must be positive";
  if not (Float.is_finite retry_delay) || retry_delay < 0. then
    invalid_arg "Export_session: retry_delay must be finite and nonnegative";
  let ids = Hashtbl.create 16 in
  List.iter
    (fun (item : item) ->
      if Hashtbl.mem ids item.id then
        invalid_arg "Export_session: duplicate item identifier";
      Hashtbl.add ids item.id ())
    items;
  let result, resolver = Lwt.wait () in
  let entries =
    Array.of_list
      (List.map
         (fun item -> { item; state = Pending; retry_ready = false; timer = None })
         items)
  in
  let t = {
    entries; parallelism; max_attempts; retry_delay; prepare; publish;
    phase = Preparing; active = 0; stop_reason = None;
    pumping = false; pump_again = false; result; resolver;
  } in
  pump t;
  t

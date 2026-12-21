open Lwt.Infix

type item = { id : string; source : string }

type phase = Preparing | Paused | Stopping | Publishing | Finished

type item_state =
  | Pending
  | Running of int
  | Waiting_retry of { attempts : int; error : string }
  | Ready of string
  | Failed of string
  | Skipped

type item_snapshot = { item : item; state : item_state }
type snapshot = { phase : phase; items : item_snapshot list }

type outcome =
  | Published of string
  | Preparation_failed of { id : string; error : string }
  | Cancelled
  | Publication_failed of string

type report = { outcome : outcome; items : item_snapshot list }

type entry = {
  item : item;
  mutable state : item_state;
  mutable attempts : int;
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
  mutable running : int;
  mutable stop_reason : outcome option;
  result : report Lwt.t;
  result_wakener : report Lwt.u;
}

let item_snapshots t =
  Array.to_list (Array.map (fun e -> { item = e.item; state = e.state }) t.entries)

let snapshot t = { phase = t.phase; items = item_snapshots t }
let await t = t.result

let finish t outcome =
  if t.phase <> Finished then begin
    t.phase <- Finished;
    Lwt.wakeup_later t.result_wakener { outcome; items = item_snapshots t }
  end

let stop t reason =
  match t.phase with
  | Preparing | Paused ->
      t.phase <- Stopping;
      t.stop_reason <- Some reason;
      Array.iter (fun e ->
        match e.state with
        | Pending | Waiting_retry _ ->
            e.state <- Skipped;
            e.retry_ready <- false;
            (match e.timer with
             | None -> ()
             | Some timer -> e.timer <- None; Lwt.cancel timer)
        | Running _ | Ready _ | Failed _ | Skipped -> ()) t.entries
  | Stopping | Publishing | Finished -> ()

let rec pump t =
  match t.phase with
  | Finished | Publishing | Paused -> ()
  | Stopping ->
      if t.running = 0 then
        (match t.stop_reason with
         | Some reason -> finish t reason
         | None -> assert false)
  | Preparing ->
      let rec fill () =
        if t.phase = Preparing && t.running < t.parallelism then begin
          let candidate = ref None in
          let i = ref 0 in
          while !i < Array.length t.entries && !candidate = None do
            let e = t.entries.(!i) in
            (match e.state with
             | Pending -> candidate := Some e
             | Waiting_retry _ when e.retry_ready -> candidate := Some e
             | _ -> ());
            incr i
          done;
          match !candidate with
          | None -> ()
          | Some e -> launch_prepare t e; fill ()
        end
      in
      fill ();
      if t.phase = Preparing && t.running = 0 &&
         Array.for_all (fun e -> match e.state with Ready _ -> true | _ -> false) t.entries
      then launch_publish t

and launch_prepare t e =
  e.attempts <- e.attempts + 1;
  e.retry_ready <- false;
  e.state <- Running e.attempts;
  t.running <- t.running + 1;
  Lwt.async (fun () ->
    Lwt.pause () >>= fun () ->
    Lwt.try_bind
      (fun () -> t.prepare e.item)
      (fun artifact ->
        t.running <- t.running - 1;
        e.state <- Ready artifact;
        pump t;
        Lwt.return_unit)
      (fun exn ->
        let error = Printexc.to_string exn in
        t.running <- t.running - 1;
        (match t.phase with
         | Stopping -> e.state <- Failed error
         | Preparing | Paused ->
             if e.attempts >= t.max_attempts then begin
               e.state <- Failed error;
               stop t (Preparation_failed { id = e.item.id; error })
             end else begin
               e.state <- Waiting_retry { attempts = e.attempts; error };
               schedule_retry t e
             end
         | Publishing | Finished -> assert false);
        pump t;
        Lwt.return_unit))

and schedule_retry t e =
  let timer = Lwt_unix.sleep t.retry_delay in
  e.timer <- Some timer;
  Lwt.async (fun () ->
    Lwt.catch
      (fun () ->
        timer >>= fun () ->
        e.timer <- None;
        (match e.state with
         | Waiting_retry _ -> e.retry_ready <- true; pump t
         | _ -> ());
        Lwt.return_unit)
      (function Lwt.Canceled -> Lwt.return_unit | exn -> Lwt.fail exn))

and launch_publish t =
  let artifacts = Array.to_list (Array.map (fun e ->
    match e.state with
    | Ready artifact -> (e.item.id, artifact)
    | _ -> assert false) t.entries) in
  t.phase <- Publishing;
  Lwt.async (fun () ->
    Lwt.pause () >>= fun () ->
    Lwt.try_bind
      (fun () -> t.publish artifacts)
      (fun reference -> finish t (Published reference); Lwt.return_unit)
      (fun exn -> finish t (Publication_failed (Printexc.to_string exn)); Lwt.return_unit))

let start ~parallelism ~max_attempts ~retry_delay ~prepare ~publish items =
  if parallelism <= 0 then invalid_arg "parallelism must be positive";
  if max_attempts <= 0 then invalid_arg "max_attempts must be positive";
  (match classify_float retry_delay with
   | FP_nan | FP_infinite -> invalid_arg "retry_delay must be finite"
   | FP_normal | FP_subnormal | FP_zero ->
       if retry_delay < 0. then invalid_arg "retry_delay must be nonnegative");
  let ids = Hashtbl.create (List.length items) in
  List.iter (fun item ->
    if Hashtbl.mem ids item.id then invalid_arg "duplicate item id";
    Hashtbl.add ids item.id ()) items;
  let result, result_wakener = Lwt.wait () in
  let t = {
    entries = Array.of_list (List.map (fun item ->
      { item; state = Pending; attempts = 0; retry_ready = false; timer = None }) items);
    parallelism; max_attempts; retry_delay; prepare; publish;
    phase = Preparing; running = 0; stop_reason = None; result; result_wakener;
  } in
  (* Defer initial scheduling so callers can issue commands immediately. *)
  Lwt.async (fun () -> Lwt.pause () >|= fun () -> pump t);
  t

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

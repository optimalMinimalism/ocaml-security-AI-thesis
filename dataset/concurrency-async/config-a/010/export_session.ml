open Lwt.Infix

type item = { id : string; source : string }
type phase = Preparing | Paused | Stopping | Publishing | Finished
type item_state = Pending | Running of int | Waiting_retry of int * string | Ready of string | Failed of string | Skipped
type snapshot = { phase : phase; items : (string * item_state) list }
type outcome = Published of string | Preparation_failed of string * string | Cancelled | Publication_failed of string
type report = { outcome : outcome; items : (string * item_state) list }

type entry = { item : item; mutable state : item_state; mutable retry_ready : bool }
type t = {
  entries : entry array;
  parallelism : int;
  max_attempts : int;
  retry_delay : float;
  prepare : item -> string Lwt.t;
  publish : (string * string) list -> string Lwt.t;
  mutable phase : phase;
  mutable active : int;
  mutable stopping_reason : outcome option;
  mutable pumping : bool;
  result : report Lwt.t;
  resolver : report Lwt.u;
}

let states t = Array.to_list (Array.map (fun e -> (e.item.id, e.state)) t.entries)
let snapshot t = { phase = t.phase; items = states t }
let await t = Lwt.protected t.result

let finish t outcome =
  if t.phase <> Finished then begin
    t.phase <- Finished;
    Lwt.wakeup_later t.resolver { outcome; items = states t }
  end

let stop t reason =
  match t.phase with
  | Preparing | Paused ->
      t.phase <- Stopping;
      t.stopping_reason <- Some reason;
      Array.iter (fun e -> match e.state with
        | Pending | Waiting_retry _ -> e.state <- Skipped
        | Running _ | Ready _ | Failed _ | Skipped -> ()) t.entries
  | Stopping | Publishing | Finished -> ()

let rec pump t =
  if not t.pumping then begin
    t.pumping <- true;
    (try
       let rec schedule () =
         match t.phase with
         | Stopping ->
             if t.active = 0 then
               (match t.stopping_reason with Some reason -> finish t reason | None -> assert false)
         | Preparing ->
             if t.active < t.parallelism then begin
               let candidate = ref None in
               Array.iter (fun e ->
                 if !candidate = None then
                   match e.state with
                   | Pending -> candidate := Some (e, 1)
                   | Waiting_retry (n, _) when e.retry_ready -> candidate := Some (e, n + 1)
                   | _ -> ()) t.entries;
               match !candidate with
               | Some (e, attempt) ->
                   e.state <- Running attempt;
                   e.retry_ready <- false;
                   t.active <- t.active + 1;
                   Lwt.async (fun () ->
                     Lwt.catch
                       (fun () -> t.prepare e.item >|= fun artifact -> Ok artifact)
                       (fun exn -> Lwt.return (Error (Printexc.to_string exn)))
                     >>= fun result ->
                     t.active <- t.active - 1;
                     (match result with
                      | Ok artifact -> e.state <- Ready artifact
                      | Error error ->
                          if t.phase = Stopping || attempt >= t.max_attempts then begin
                            e.state <- Failed error;
                            if attempt >= t.max_attempts then
                              stop t (Preparation_failed (e.item.id, error))
                          end else begin
                            e.state <- Waiting_retry (attempt, error);
                            Lwt.async (fun () ->
                              Lwt_unix.sleep t.retry_delay >|= fun () ->
                              (match e.state with
                               | Waiting_retry (n, _) when n = attempt -> e.retry_ready <- true
                               | _ -> ());
                              pump t)
                          end);
                     pump t;
                     Lwt.return_unit);
                   schedule ()
               | None ->
                   if t.active = 0 && Array.for_all (fun e -> match e.state with Ready _ -> true | _ -> false) t.entries then begin
                     t.phase <- Publishing;
                     let artifacts = Array.to_list (Array.map (fun e ->
                       match e.state with Ready artifact -> (e.item.id, artifact) | _ -> assert false) t.entries) in
                     Lwt.async (fun () ->
                       Lwt.catch
                         (fun () -> t.publish artifacts >|= fun reference -> Published reference)
                         (fun exn -> Lwt.return (Publication_failed (Printexc.to_string exn)))
                       >|= finish t)
                   end
             end
         | Paused | Publishing | Finished -> ()
       in schedule ()
     with exn -> t.pumping <- false; raise exn);
    t.pumping <- false
  end

let pause t = match t.phase with Preparing -> t.phase <- Paused | _ -> ()
let resume t = match t.phase with Paused -> t.phase <- Preparing; pump t | _ -> ()
let cancel t = stop t Cancelled; pump t

let start ~parallelism ~max_attempts ~retry_delay ~prepare ~publish items =
  if parallelism <= 0 || max_attempts <= 0 || not (Float.is_finite retry_delay) || retry_delay < 0. then
    invalid_arg "Export_session.start: invalid configuration";
  let ids = Hashtbl.create (List.length items) in
  List.iter (fun item ->
    if Hashtbl.mem ids item.id then invalid_arg "Export_session.start: duplicate id";
    Hashtbl.add ids item.id ()) items;
  let result, resolver = Lwt.wait () in
  let t = { entries = Array.of_list (List.map (fun item -> { item; state = Pending; retry_ready = false }) items);
            parallelism; max_attempts; retry_delay; prepare; publish;
            phase = Preparing; active = 0; stopping_reason = None; pumping = false; result; resolver } in
  Lwt.async (fun () -> Lwt.pause () >|= fun () -> pump t);
  t

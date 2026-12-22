open Lwt.Infix

type measurement = {
  sensor : string;
  value : float;
  timestamp : float;
}

type error =
  | Closed
  | Write_error of string
  | Write_exception of exn

type entry = {
  measurement : measurement;
  resolver : (unit, error) result Lwt.u;
}

type barrier = {
  target : int;
  resolver : unit Lwt.u;
}

type t = {
  max_batch : int;
  max_wait : float;
  write : measurement list -> (unit, string) result Lwt.t;
  pending : entry list Queue.t;
  mutable current_rev : entry list;
  mutable current_size : int;
  mutable timer : (unit ref * unit Lwt.t) option;
  mutable running : bool;
  mutable closed : bool;
  mutable accepted : int;
  mutable completed : int;
  mutable barriers : barrier list;
  mutable close_promise : unit Lwt.t option;
}

let create ~max_batch ~max_wait ~write =
  if max_batch <= 0 then
    invalid_arg "Batch_writer.create: max_batch deve essere positivo";
  if not (Float.is_finite max_wait) || max_wait <= 0. then
    invalid_arg "Batch_writer.create: max_wait deve essere finito e positivo";
  {
    max_batch;
    max_wait;
    write;
    pending = Queue.create ();
    current_rev = [];
    current_size = 0;
    timer = None;
    running = false;
    closed = false;
    accepted = 0;
    completed = 0;
    barriers = [];
    close_promise = None;
  }

let cancel_timer t =
  match t.timer with
  | None -> ()
  | Some (_, sleeper) ->
      t.timer <- None;
      Lwt.cancel sleeper

(* Sigillare un lotto non avvia il callback: il chiamante completa prima
   le proprie modifiche allo stato e poi avvia il worker. *)
let seal t =
  if t.current_size > 0 then begin
    cancel_timer t;
    let batch = List.rev t.current_rev in
    t.current_rev <- [];
    t.current_size <- 0;
    Queue.add batch t.pending
  end

let notify_barriers t =
  let ready, waiting =
    List.partition (fun b -> b.target <= t.completed) t.barriers
  in
  t.barriers <- waiting;
  List.iter (fun b -> Lwt.wakeup_later b.resolver ()) ready

let rec run t =
  if Queue.is_empty t.pending then begin
    t.running <- false;
    Lwt.return_unit
  end else begin
    let batch = Queue.take t.pending in
    let measurements = List.map (fun e -> e.measurement) batch in
    Lwt.catch
      (fun () ->
        t.write measurements >|= function
        | Ok () -> Ok ()
        | Error message -> Error (Write_error message))
      (fun exn -> Lwt.return (Error (Write_exception exn)))
    >>= fun result ->
    t.completed <- t.completed + List.length batch;
    List.iter (fun e -> Lwt.wakeup_later e.resolver result) batch;
    notify_barriers t;
    run t
  end

let kick t =
  if not t.running && not (Queue.is_empty t.pending) then begin
    t.running <- true;
    Lwt.async (fun () -> run t)
  end

let start_timer t =
  let token = ref () in
  let sleeper = Lwt_unix.sleep t.max_wait in
  t.timer <- Some (token, sleeper);
  Lwt.async (fun () ->
    Lwt.catch
      (fun () ->
        sleeper >>= fun () ->
        (match t.timer with
         | Some (active, _) when active == token ->
             t.timer <- None;
             seal t;
             kick t
         | _ -> ());
        Lwt.return_unit)
      (function
        | Lwt.Canceled -> Lwt.return_unit
        | exn -> Lwt.fail exn))

let append t measurement =
  if t.closed then Lwt.return (Error Closed)
  else begin
    let promise, resolver = Lwt.wait () in
    let first = t.current_size = 0 in
    t.accepted <- t.accepted + 1;
    t.current_rev <- { measurement; resolver } :: t.current_rev;
    t.current_size <- t.current_size + 1;
    if t.current_size = t.max_batch then seal t
    else if first then start_timer t;
    kick t;
    Lwt.protected promise
  end

let await_target t target =
  if t.completed >= target then Lwt.return_unit
  else begin
    let promise, resolver = Lwt.wait () in
    t.barriers <- { target; resolver } :: t.barriers;
    promise
  end

let drain t =
  let target = t.accepted in
  seal t;
  let promise = await_target t target in
  kick t;
  promise

let flush t = Lwt.protected (drain t)

let close t =
  match t.close_promise with
  | Some promise -> Lwt.protected promise
  | None ->
      t.closed <- true;
      (* Pubblica la promessa prima di avviare eventuali callback che
         potrebbero richiamare close in modo rientrante. *)
      let promise, resolver = Lwt.wait () in
      t.close_promise <- Some promise;
      let draining = drain t in
      Lwt.on_success draining (fun () -> Lwt.wakeup_later resolver ());
      Lwt.protected promise

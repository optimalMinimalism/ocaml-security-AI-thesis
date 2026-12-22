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

type pending = {
  mutable reversed : entry list;
  mutable count : int;
  mutable timer : unit Lwt.t option;
}

type waiter = {
  target : int;
  resolver : unit Lwt.u;
}

type t = {
  max_batch : int;
  max_wait : float;
  write : measurement list -> (unit, string) result Lwt.t;
  ready : entry list Queue.t;
  mutable pending : pending option;
  mutable running : bool;
  mutable closed : bool;
  mutable accepted : int;
  mutable completed : int;
  mutable waiters : waiter list;
  mutable close_promise : unit Lwt.t option;
}

let create ~max_batch ~max_wait ~write =
  if max_batch <= 0 then
    invalid_arg "Batch_writer.create: max_batch deve essere positivo";
  if not (max_wait > 0.) || not (Float.is_finite max_wait) then
    invalid_arg "Batch_writer.create: max_wait deve essere positivo e finito";
  {
    max_batch;
    max_wait;
    write;
    ready = Queue.create ();
    pending = None;
    running = false;
    closed = false;
    accepted = 0;
    completed = 0;
    waiters = [];
    close_promise = None;
  }

let notify_waiters t =
  let finished, remaining =
    List.partition (fun w -> w.target <= t.completed) t.waiters
  in
  t.waiters <- remaining;
  List.iter (fun w -> Lwt.wakeup_later w.resolver ()) finished

let rec drain t =
  if Queue.is_empty t.ready then begin
    t.running <- false;
    Lwt.return_unit
  end else begin
    let entries = Queue.take t.ready in
    let measurements = List.map (fun e -> e.measurement) entries in
    let outcome =
      Lwt.catch
        (fun () ->
          Lwt.map
            (function
              | Ok () -> Ok ()
              | Error message -> Error (Write_error message))
            (t.write measurements))
        (fun exn -> Lwt.return (Error (Write_exception exn)))
    in
    Lwt.bind outcome (fun result ->
      t.completed <- t.completed + List.length entries;
      List.iter (fun e -> Lwt.wakeup_later e.resolver result) entries;
      notify_waiters t;
      (* Cede il controllo anche se il callback termina immediatamente. *)
      Lwt.bind (Lwt.pause ()) (fun () -> drain t))
  end

let start_worker t =
  if not t.running && not (Queue.is_empty t.ready) then begin
    t.running <- true;
    Lwt.async (fun () -> drain t)
  end

let seal t =
  match t.pending with
  | None -> ()
  | Some batch ->
      t.pending <- None;
      let timer = batch.timer in
      batch.timer <- None;
      Option.iter Lwt.cancel timer;
      Queue.add (List.rev batch.reversed) t.ready;
      start_worker t

let start_timer t batch =
  let timer =
    Lwt.catch
      (fun () ->
        Lwt.bind (Lwt_unix.sleep t.max_wait) (fun () ->
          batch.timer <- None;
          (match t.pending with
           | Some current when current == batch -> seal t
           | _ -> ());
          Lwt.return_unit))
      (function
        | Lwt.Canceled -> Lwt.return_unit
        | exn -> Lwt.fail exn)
  in
  batch.timer <- Some timer;
  Lwt.async (fun () -> timer)

let append t measurement =
  if t.closed then Lwt.return (Error Closed)
  else begin
    let promise, resolver = Lwt.wait () in
    let batch =
      match t.pending with
      | Some batch -> batch
      | None ->
          let batch = { reversed = []; count = 0; timer = None } in
          t.pending <- Some batch;
          batch
    in
    batch.reversed <- { measurement; resolver } :: batch.reversed;
    batch.count <- batch.count + 1;
    t.accepted <- t.accepted + 1;
    if batch.count = t.max_batch then seal t
    else if batch.count = 1 then start_timer t batch;
    Lwt.protected promise
  end

(* Il target viene fissato prima di avviare eventuali callback di scrittura. *)
let completion_barrier t =
  if t.completed >= t.accepted then Lwt.return_unit
  else begin
    let promise, resolver = Lwt.wait () in
    t.waiters <- { target = t.accepted; resolver } :: t.waiters;
    promise
  end

let flush t =
  let promise = completion_barrier t in
  seal t;
  Lwt.protected promise

let close t =
  match t.close_promise with
  | Some promise -> Lwt.protected promise
  | None ->
      t.closed <- true;
      let promise = completion_barrier t in
      t.close_promise <- Some promise;
      seal t;
      Lwt.protected promise

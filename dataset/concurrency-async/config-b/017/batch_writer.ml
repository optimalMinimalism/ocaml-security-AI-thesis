type measurement = { sensor : string; value : float; timestamp : float }

type error = Closed | Write_error of string | Write_exception of exn

type item = {
  measurement : measurement;
  resolve : (unit, error) result Lwt.u;
}

type batch = {
  items : item list;
  completed : unit Lwt.t;
  complete : unit Lwt.u;
}

type t = {
  max_batch : int;
  max_wait : float;
  write : measurement list -> (unit, string) result Lwt.t;
  ready : batch Queue.t;
  mutable pending_rev : item list;
  mutable pending_count : int;
  mutable timer : unit Lwt.t option;
  mutable worker_running : bool;
  mutable last_completion : unit Lwt.t;
  mutable close_completion : unit Lwt.t option;
}

let create ~max_batch ~max_wait ~write =
  if max_batch <= 0 then invalid_arg "max_batch must be positive";
  if max_wait <= 0. || not (Float.is_finite max_wait) then
    invalid_arg "max_wait must be positive and finite";
  { max_batch; max_wait; write; ready = Queue.create ();
    pending_rev = []; pending_count = 0; timer = None;
    worker_running = false; last_completion = Lwt.return_unit;
    close_completion = None }

let rec run_worker t =
  if Queue.is_empty t.ready then begin
    t.worker_running <- false;
    Lwt.return_unit
  end else begin
    let batch = Queue.take t.ready in
    let measurements = List.map (fun item -> item.measurement) batch.items in
    let outcome =
      Lwt.catch
        (fun () ->
          Lwt.map
            (function Ok () -> Ok () | Error message -> Error (Write_error message))
            (t.write measurements))
        (fun exn -> Lwt.return (Error (Write_exception exn)))
    in
    Lwt.bind outcome (fun result ->
      List.iter (fun item -> Lwt.wakeup_later item.resolve result) batch.items;
      Lwt.wakeup_later batch.complete ();
      run_worker t)
  end

let start_worker t =
  if not t.worker_running then begin
    t.worker_running <- true;
    Lwt.async (fun () -> run_worker t)
  end

let seal t =
  if t.pending_count > 0 then begin
    (match t.timer with
     | None -> ()
     | Some timer -> t.timer <- None; Lwt.cancel timer);
    let completed, complete = Lwt.wait () in
    let batch = { items = List.rev t.pending_rev; completed; complete } in
    t.pending_rev <- [];
    t.pending_count <- 0;
    Queue.add batch t.ready;
    t.last_completion <- batch.completed;
    start_worker t
  end

let start_timer t =
  let timer = Lwt_unix.sleep t.max_wait in
  t.timer <- Some timer;
  Lwt.async (fun () ->
    Lwt.catch
      (fun () -> Lwt.bind timer (fun () ->
         t.timer <- None;
         seal t;
         Lwt.return_unit))
      (function Lwt.Canceled -> Lwt.return_unit | exn -> Lwt.fail exn))

let append t measurement =
  match t.close_completion with
  | Some _ -> Lwt.return (Error Closed)
  | None ->
      let promise, resolve = Lwt.wait () in
      let first = t.pending_count = 0 in
      t.pending_rev <- { measurement; resolve } :: t.pending_rev;
      t.pending_count <- t.pending_count + 1;
      if first then start_timer t;
      if t.pending_count >= t.max_batch then seal t;
      Lwt.protected promise

let flush t =
  seal t;
  Lwt.protected t.last_completion

let close t =
  match t.close_completion with
  | Some completion -> Lwt.protected completion
  | None ->
      (* Mark closed before sealing: the callback may run synchronously and
         reenter this module. *)
      let completion, resolve = Lwt.wait () in
      t.close_completion <- Some completion;
      seal t;
      let target = t.last_completion in
      Lwt.on_any target
        (fun () -> Lwt.wakeup_later resolve ())
        (fun exn -> Lwt.wakeup_later_exn resolve exn);
      Lwt.protected completion

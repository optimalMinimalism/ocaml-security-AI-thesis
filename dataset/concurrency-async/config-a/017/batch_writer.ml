open Lwt.Infix

type measurement = { sensor : string; value : float; timestamp : float }
type error = Closed | Write_error of string | Write_exception of exn

type item = {
  measurement : measurement;
  result : (unit, error) result Lwt.t;
  resolve : (unit, error) result Lwt.u;
}

type batch = {
  items : item list;
  finished : unit Lwt.t;
  finish : unit Lwt.u;
}

type t = {
  max_batch : int;
  max_wait : float;
  write : measurement list -> (unit, string) result Lwt.t;
  mutable pending : item list;
  mutable count : int;
  mutable timer : unit Lwt.t option;
  mutable tail : unit Lwt.t;
  mutable closed : bool;
  mutable closing : unit Lwt.t option;
}

let create ~max_batch ~max_wait ~write =
  if max_batch <= 0 then invalid_arg "max_batch must be positive";
  if not (max_wait > 0.) || not (Float.is_finite max_wait) then
    invalid_arg "max_wait must be finite and positive";
  { max_batch; max_wait; write; pending = []; count = 0; timer = None;
    tail = Lwt.return_unit; closed = false; closing = None }

let seal t =
  if t.count > 0 then begin
    (match t.timer with None -> () | Some timer -> Lwt.cancel timer);
    t.timer <- None;
    let finished, finish = Lwt.wait () in
    let batch = { items = List.rev t.pending; finished; finish } in
    t.pending <- [];
    t.count <- 0;
    let previous = t.tail in
    t.tail <- batch.finished;
    Lwt.async (fun () ->
      previous >>= fun () ->
      Lwt.catch
        (fun () ->
          t.write (List.map (fun item -> item.measurement) batch.items)
          >|= function Ok () -> Ok () | Error message -> Error (Write_error message))
        (fun exn -> Lwt.return (Error (Write_exception exn)))
      >|= fun outcome ->
      List.iter (fun item -> Lwt.wakeup_later item.resolve outcome) batch.items;
      Lwt.wakeup_later batch.finish ())
  end

let append t measurement =
  if t.closed then Lwt.return (Error Closed)
  else begin
    let result, resolve = Lwt.wait () in
    let item = { measurement; result; resolve } in
    let first = t.count = 0 in
    t.pending <- item :: t.pending;
    t.count <- t.count + 1;
    if first then begin
      let timer = Lwt_unix.sleep t.max_wait in
      t.timer <- Some timer;
      Lwt.async (fun () ->
        Lwt.catch
          (fun () -> timer >|= fun () -> t.timer <- None; seal t)
          (function Lwt.Canceled -> Lwt.return_unit | exn -> Lwt.fail exn))
    end;
    if t.count >= t.max_batch then seal t;
    Lwt.protected result
  end

let flush t =
  seal t;
  Lwt.protected t.tail

let close t =
  match t.closing with
  | Some completion -> Lwt.protected completion
  | None ->
      t.closed <- true;
      seal t;
      let completion = t.tail in
      t.closing <- Some completion;
      Lwt.protected completion

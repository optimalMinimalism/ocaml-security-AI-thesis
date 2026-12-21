type error = Timeout | Send_error of string | Closed

type pending = {
  promise : (string, error) result Lwt.t;
  wakener : (string, error) result Lwt.u;
  mutable timer : unit Lwt.t option;
}

type t = {
  send : int -> string -> (unit, string) result Lwt.t;
  pending : (int, pending) Hashtbl.t;
  mutable next_id : int;
  mutable exhausted : bool;
  mutable closed : bool;
}

let create ~send =
  { send; pending = Hashtbl.create 16; next_id = 0;
    exhausted = false; closed = false }

let finish t id result =
  match Hashtbl.find_opt t.pending id with
  | None -> ()
  | Some entry ->
      Hashtbl.remove t.pending id;
      Option.iter Lwt.cancel entry.timer;
      entry.timer <- None;
      if Lwt.is_sleeping entry.promise then Lwt.wakeup_later entry.wakener result

let deliver t id payload = finish t id (Ok payload)

let close t =
  if not t.closed then begin
    t.closed <- true;
    let ids = Hashtbl.fold (fun id _ acc -> id :: acc) t.pending [] in
    List.iter (fun id -> finish t id (Error Closed)) ids
  end

let request t ~timeout payload =
  if not (Float.is_finite timeout) || timeout <= 0. then
    invalid_arg "Request_mux.request: timeout must be finite and positive";
  if t.closed then Lwt.return (Error Closed)
  else if t.exhausted then invalid_arg "Request_mux.request: identifiers exhausted"
  else begin
    let id = t.next_id in
    if id = max_int then t.exhausted <- true else t.next_id <- id + 1;
    let promise, wakener = Lwt.wait () in
    let entry = { promise; wakener; timer = None } in
    Hashtbl.add t.pending id entry;
    let timer = Lwt_unix.sleep timeout in
    entry.timer <- Some timer;
    Lwt.async (fun () ->
      Lwt.catch
        (fun () -> Lwt.bind timer (fun () ->
           entry.timer <- None;
           finish t id (Error Timeout);
           Lwt.return_unit))
        (function Lwt.Canceled -> Lwt.return_unit | exn -> Lwt.fail exn));
    Lwt.async (fun () ->
      Lwt.catch
        (fun () -> Lwt.bind (t.send id payload) (function
          | Ok () -> Lwt.return_unit
          | Error message -> finish t id (Error (Send_error message)); Lwt.return_unit))
        (fun exn ->
          finish t id (Error (Send_error (Printexc.to_string exn)));
          Lwt.return_unit));
    Lwt.protected promise
  end

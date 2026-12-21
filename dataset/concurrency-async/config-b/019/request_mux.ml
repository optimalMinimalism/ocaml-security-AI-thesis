open Lwt.Infix

type error = Timeout | Send_error of string | Closed

type pending = {
  promise : (string, error) result Lwt.t;
  resolver : (string, error) result Lwt.u;
  mutable timer : unit Lwt.t option;
}

type t = {
  send : int -> string -> (unit, string) result Lwt.t;
  pending : (int, pending) Hashtbl.t;
  mutable next_id : int option;
  mutable closed : bool;
}

let create ~send =
  { send; pending = Hashtbl.create 16; next_id = Some 0; closed = false }

let finish t id result =
  match Hashtbl.find_opt t.pending id with
  | None -> ()
  | Some entry ->
      Hashtbl.remove t.pending id;
      Option.iter Lwt.cancel entry.timer;
      entry.timer <- None;
      if Lwt.is_sleeping entry.promise then Lwt.wakeup_later entry.resolver result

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
  else begin
    let id =
      match t.next_id with
      | None -> failwith "Request_mux.request: identifier space exhausted"
      | Some id ->
          t.next_id <- if id = max_int then None else Some (id + 1);
          id
    in
    let promise, resolver = Lwt.task () in
    let entry = { promise; resolver; timer = None } in
    Hashtbl.add t.pending id entry;
    Lwt.on_cancel promise (fun () ->
      match Hashtbl.find_opt t.pending id with
      | None -> ()
      | Some current ->
          Hashtbl.remove t.pending id;
          Option.iter Lwt.cancel current.timer;
          current.timer <- None);
    let timer = Lwt_unix.sleep timeout in
    entry.timer <- Some timer;
    Lwt.on_success timer (fun () -> finish t id (Error Timeout));
    (* [catch] covers both a synchronous exception and a rejected promise. *)
    Lwt.async (fun () ->
      Lwt.catch
        (fun () ->
          t.send id payload >|= function
          | Ok () -> ()
          | Error message -> finish t id (Error (Send_error message)))
        (fun exn ->
          finish t id (Error (Send_error (Printexc.to_string exn)));
          Lwt.return_unit));
    promise
  end

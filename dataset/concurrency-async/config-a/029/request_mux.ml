type error = Timeout | Send_error of string | Closed

type pending = {
  promise : (string, error) result Lwt.t;
  resolver : (string, error) result Lwt.u;
  timer : unit Lwt.t;
}

type t = {
  send : int -> string -> (unit, string) result Lwt.t;
  pending : (int, pending) Hashtbl.t;
  mutable next_id : int option;
  mutable closed : bool;
}

let create ~send =
  { send; pending = Hashtbl.create 16; next_id = Some 0; closed = false }

(* Nessun punto di sospensione fra verifica, rimozione e risoluzione. *)
let finish t id entry outcome =
  match Hashtbl.find_opt t.pending id with
  | Some current when current == entry ->
      Hashtbl.remove t.pending id;
      Lwt.cancel entry.timer;
      Lwt.wakeup_later entry.resolver outcome
  | _ -> ()

let deliver t id payload =
  match Hashtbl.find_opt t.pending id with
  | None -> ()
  | Some entry -> finish t id entry (Ok payload)

let close t =
  if not t.closed then begin
    t.closed <- true;
    let entries =
      Hashtbl.fold (fun id entry acc -> (id, entry) :: acc) t.pending []
    in
    List.iter (fun (id, entry) -> finish t id entry (Error Closed)) entries
  end

let valid_timeout timeout =
  timeout > 0. &&
  match classify_float timeout with
  | FP_normal | FP_subnormal -> true
  | FP_zero | FP_infinite | FP_nan -> false

let request t ~timeout payload =
  if not (valid_timeout timeout) then
    invalid_arg "Request_mux.request: timeout must be finite and positive";
  if t.closed then Lwt.return (Error Closed)
  else begin
    let id =
      match t.next_id with
      | None -> invalid_arg "Request_mux.request: identifier space exhausted"
      | Some id ->
          t.next_id <- if id = max_int then None else Some (id + 1);
          id
    in
    (* Il timer viene avviato prima di invocare il trasporto. *)
    let timer = Lwt_unix.sleep timeout in
    let promise, resolver = Lwt.wait () in
    let entry = { promise; resolver; timer } in
    Hashtbl.add t.pending id entry;
    Lwt.on_success timer (fun () -> finish t id entry (Error Timeout));
    (* Registrazione già completata: anche una deliver sincrona è valida.
       try_bind intercetta sia eccezioni immediate sia promesse fallite. *)
    Lwt.async (fun () ->
      Lwt.try_bind
        (fun () -> t.send id payload)
        (fun result ->
          (match result with
           | Ok () -> ()
           | Error message -> finish t id entry (Error (Send_error message)));
          Lwt.return_unit)
        (fun exn ->
          finish t id entry (Error (Send_error (Printexc.to_string exn)));
          Lwt.return_unit));
    Lwt.protected entry.promise
  end

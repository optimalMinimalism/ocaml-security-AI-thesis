open Lwt.Infix

type error = Timeout | Send_error of string | Closed

type pending = {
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
  { send; pending = Hashtbl.create 32; next_id = Some 0; closed = false }

let stop_timer entry =
  match entry.timer with
  | None -> ()
  | Some timer ->
      entry.timer <- None;
      Lwt.cancel timer

(* Rimuovere prima di risvegliare rende atomica la scelta del vincitore
   rispetto agli altri callback dello stesso event loop. *)
let finish t id result =
  match Hashtbl.find_opt t.pending id with
  | None -> ()
  | Some entry ->
      Hashtbl.remove t.pending id;
      stop_timer entry;
      Lwt.wakeup_later entry.resolver result

let deliver t id payload = finish t id (Ok payload)

let close t =
  if not t.closed then begin
    t.closed <- true;
    let entries = Hashtbl.fold (fun _ entry acc -> entry :: acc) t.pending [] in
    Hashtbl.clear t.pending;
    List.iter
      (fun entry ->
        stop_timer entry;
        Lwt.wakeup_later entry.resolver (Error Closed))
      entries
  end

let request t ~timeout payload =
  if not (Float.is_finite timeout && timeout > 0.) then
    invalid_arg "Request_mux.request: timeout must be finite and positive";
  if t.closed then Lwt.return (Error Closed)
  else
    match t.next_id with
    | None ->
        close t;
        Lwt.return (Error Closed)
    | Some id ->
        t.next_id <- if id = max_int then None else Some (id + 1);
        let promise, resolver = Lwt.wait () in
        let entry = { resolver; timer = None } in
        Hashtbl.add t.pending id entry;
        (* Registrato prima di send: anche un invio ancora pendente può
           scadere, e una consegna sincrona trova già la richiesta. *)
        let timer = Lwt_unix.sleep timeout in
        entry.timer <- Some timer;
        Lwt.async (fun () ->
            Lwt.catch
              (fun () ->
                timer >>= fun () ->
                entry.timer <- None;
                finish t id (Error Timeout);
                Lwt.return_unit)
              (function
                | Lwt.Canceled -> Lwt.return_unit
                | exn ->
                    entry.timer <- None;
                    finish t id (Error (Send_error (Printexc.to_string exn)));
                    Lwt.return_unit));
        Lwt.async (fun () ->
            Lwt.try_bind
              (fun () -> t.send id payload)
              (fun result ->
                (match result with
                 | Ok () -> ()
                 | Error message -> finish t id (Error (Send_error message)));
                Lwt.return_unit)
              (fun exn ->
                finish t id (Error (Send_error (Printexc.to_string exn)));
                Lwt.return_unit));
        promise

open Lwt.Infix
open Engine

module Make (Time : Mirage_time.S) (Config : Mirage_kv.RO) (Store : Mirage_kv.RW) = struct
  type t = {
    cfg : config; store : Store.t; lock : Lwt_mutex.t;
    changed : unit Lwt_condition.t;
    mutable state : state; mutable failure : string option;
    mutable generation : int;
  }
  let key = Mirage_kv.Key.v "stato.json"
  let storage_error e = Format.asprintf "%a" Store.pp_write_error e
  let freeze t message =
    t.failure <- Some message;
    Lwt_condition.broadcast t.changed ()
  let save t next =
    Lwt.catch
      (fun () ->
        Store.set t.store key (Codec.text (Codec.snapshot t.cfg next)) >>= function
        | Error e -> freeze t (storage_error e); Lwt.return_false
        | Ok () ->
            if active t.state <> active next then (
              t.generation <- t.generation + 1;
              Lwt_condition.broadcast t.changed ());
            t.state <- next;
            Lwt.return_true)
      (fun exn -> freeze t (Printexc.to_string exn); Lwt.return_false)
  let create config_device store =
    Config.get config_device (Mirage_kv.Key.v "configurazione.json") >>= function
    | Error e -> Lwt.fail_with (Format.asprintf "Configurazione: %a" Config.pp_error e)
    | Ok raw ->
        let cfg = Codec.config (Codec.parse raw) in
        let t = { cfg; store; lock = Lwt_mutex.create (); changed = Lwt_condition.create ();
                  state = initial cfg; failure = None; generation = 0 } in
        Lwt.catch
          (fun () -> Store.get store key >>= function
            | Ok raw -> t.state <- Codec.restore cfg (Codec.parse raw); Lwt.return_unit
            | Error (`Not_found _) -> save t t.state >|= fun _ -> ()
            | Error e ->
                freeze t (Format.asprintf "Lettura snapshot: %a" Store.pp_error e);
                Lwt.return_unit)
          (fun exn -> freeze t ("Ripristino: " ^ Printexc.to_string exn); Lwt.return_unit)
        >|= fun () -> t
  let unavailable t =
    503, Codec.service_json t.cfg t.state t.failure
  let command t command =
    Lwt_mutex.with_lock t.lock (fun () ->
      match t.failure with
      | Some _ -> Lwt.return (unavailable t)
      | None ->
          try
            let next, reply = apply t.cfg t.state command in
            save t next >|= fun ok ->
            if not ok then unavailable t else
            let status, extra = match reply with
              | Created id -> 201, ["id", `Int id; "ciclo", Codec.cycle_json (find next id)]
              | Updated id -> 200, ["id", `Int id; "ciclo", Codec.cycle_json (find next id)]
              | Added n -> 200, ["aggiunto_ml", `Int n] in
            status, `Assoc (("volume_ml", `Int next.volume) :: extra)
          with
          | Invalid e -> Lwt.return (400, Codec.error e)
          | Missing -> Lwt.return (404, Codec.error "ciclo assente")
          | Conflict e -> Lwt.return (409, Codec.error e))
  let state t = Lwt_mutex.with_lock t.lock (fun () ->
    Lwt.return (200, Codec.service_json t.cfg t.state t.failure))
  let cycle t id = Lwt_mutex.with_lock t.lock (fun () ->
    try Lwt.return (200, `Assoc ["ciclo", Codec.cycle_json (find t.state id);
      "volume_ml", `Int t.state.volume;
      "servizio", `String (if t.failure = None then "operativo" else "errore_persistenza");
      "errore", (match t.failure with None -> `Null | Some e -> `String e)])
    with Missing -> Lwt.return (404, Codec.error "ciclo assente"))

  (* Ogni timer appartiene a un preciso intervallo di attivazione. Una pausa
     seguita subito da ripresa non puo riutilizzare il timer precedente. *)
  let rec run t =
    Lwt_mutex.with_lock t.lock (fun () ->
      let wake = Lwt_condition.wait t.changed in
      let token = if t.failure = None then active t.state else None in
      Lwt.return (wake, token, t.generation)) >>= fun (wake, token, generation) ->
    (match token with
     | None -> wake
     | Some _ ->
         Lwt.pick [
           (wake >|= fun () -> false);
           (Time.sleep_ns 1_000_000_000L >|= fun () -> true)
         ] >>= fun elapsed ->
         if not elapsed then Lwt.return_unit else
         Lwt_mutex.with_lock t.lock (fun () ->
           if t.failure <> None || generation <> t.generation || active t.state <> token then
             Lwt.return_unit
           else save t (tick t.cfg t.state) >|= fun _ -> ())) >>= fun () ->
    run t
end

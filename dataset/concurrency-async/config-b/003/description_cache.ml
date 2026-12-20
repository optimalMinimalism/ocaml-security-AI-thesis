type entry =
  | Ready of { value : string; expires_at : float }
  | Loading of string Lwt.t

type t = {
  ttl : float;
  now : unit -> float;
  load : string -> string Lwt.t;
  entries : (string, entry) Hashtbl.t;
}

let create ~ttl ~now ~load =
  if not (ttl > 0.) then
    invalid_arg "Description_cache.create: ttl deve essere positivo";
  { ttl; now; load; entries = Hashtbl.create 32 }

let start_load t key =
  let promise, resolver = Lwt.wait () in
  (* Pubblicare prima di invocare il caricatore: anche un caricatore
     sincrono o rientrante deve trovare il caricamento in corso. *)
  Hashtbl.replace t.entries key (Loading promise);
  Lwt.async (fun () ->
      Lwt.try_bind
        (fun () ->
          Lwt.map
            (fun value -> (value, t.now () +. t.ttl))
            (t.load key))
        (fun (value, expires_at) ->
          Hashtbl.replace t.entries key (Ready { value; expires_at });
          Lwt.wakeup_later resolver value;
          Lwt.return_unit)
        (fun exn ->
          (* Rimuovere prima di notificare: un nuovo get può ritentare. *)
          Hashtbl.remove t.entries key;
          Lwt.wakeup_later_exn resolver exn;
          Lwt.return_unit));
  promise

let get t key =
  match Hashtbl.find_opt t.entries key with
  | Some (Loading promise) -> promise
  | Some (Ready { value; expires_at }) when t.now () < expires_at ->
      Lwt.return value
  | Some (Ready _) | None -> start_load t key

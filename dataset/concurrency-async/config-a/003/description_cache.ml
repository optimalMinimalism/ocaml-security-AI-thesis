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
    invalid_arg "Description_cache.create: ttl must be positive";
  { ttl; now; load; entries = Hashtbl.create 32 }

let start_load t key =
  let promise, resolver = Lwt.wait () in
  (* Pubblicare la promessa prima di invocare il caricatore permette anche
     alle chiamate rientranti di trovare il caricamento in corso. *)
  Hashtbl.replace t.entries key (Loading promise);
  (* Lwt.apply converte anche le eccezioni sincrone in promesse fallite. *)
  let loading = Lwt.apply t.load key in
  Lwt.on_any loading
    (fun value ->
      let expires_at = t.now () +. t.ttl in
      Hashtbl.replace t.entries key (Ready { value; expires_at });
      Lwt.wakeup_later resolver value)
    (fun exn ->
      Hashtbl.remove t.entries key;
      Lwt.wakeup_later_exn resolver exn);
  promise

let get t key =
  match Hashtbl.find_opt t.entries key with
  | Some (Loading promise) -> promise
  | Some (Ready { value; expires_at }) when t.now () < expires_at ->
      Lwt.return value
  | Some (Ready _) | None -> start_load t key

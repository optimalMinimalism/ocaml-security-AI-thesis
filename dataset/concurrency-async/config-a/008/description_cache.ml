type entry =
  | Loading of string Lwt.t
  | Ready of string * float

type t = {
  ttl : float;
  now : unit -> float;
  load : string -> string Lwt.t;
  entries : (string, entry) Hashtbl.t;
}

let create ~ttl ~now ~load =
  if not (ttl > 0.0) then invalid_arg "Description_cache.create: ttl must be positive";
  { ttl; now; load; entries = Hashtbl.create 16 }

let get cache key =
  match Hashtbl.find_opt cache.entries key with
  | Some (Ready (value, expires)) when cache.now () < expires ->
      Lwt.return value
  | Some (Loading promise) -> promise
  | Some (Ready _) | None ->
      let promise, resolve = Lwt.wait () in
      Hashtbl.replace cache.entries key (Loading promise);
      Lwt.on_any
        (Lwt.catch
           (fun () -> cache.load key)
           (fun exn -> Lwt.fail exn))
        (fun value ->
          try
            let expires = cache.now () +. cache.ttl in
            Hashtbl.replace cache.entries key (Ready (value, expires));
            Lwt.wakeup_later resolve value
          with exn ->
            Hashtbl.remove cache.entries key;
            Lwt.wakeup_later_exn resolve exn)
        (fun exn ->
          Hashtbl.remove cache.entries key;
          Lwt.wakeup_later_exn resolve exn);
      promise

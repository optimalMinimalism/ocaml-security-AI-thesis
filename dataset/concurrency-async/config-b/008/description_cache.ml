type entry =
  | Ready of string * float
  | Loading of string Lwt.t

type t = {
  ttl : float;
  now : unit -> float;
  load : string -> string Lwt.t;
  entries : (string, entry) Hashtbl.t;
}

let create ~ttl ~now ~load =
  if not (ttl > 0.) then invalid_arg "Description_cache.create: ttl must be positive";
  { ttl; now; load; entries = Hashtbl.create 32 }

let start_load cache key =
  let promise, resolver = Lwt.wait () in
  (* Publish the pending promise before invoking user code, so even a
     reentrant request for this key observes the same load. *)
  Hashtbl.replace cache.entries key (Loading promise);
  Lwt.async (fun () ->
      Lwt.try_bind
        (fun () -> cache.load key)
        (fun value ->
          let expires = cache.now () +. cache.ttl in
          Hashtbl.replace cache.entries key (Ready (value, expires));
          Lwt.wakeup_later resolver value;
          Lwt.return_unit)
        (fun exn ->
          Hashtbl.remove cache.entries key;
          Lwt.wakeup_later_exn resolver exn;
          Lwt.return_unit));
  promise

let get cache key =
  match Hashtbl.find_opt cache.entries key with
  | Some (Loading promise) -> promise
  | Some (Ready (value, expires)) when cache.now () < expires ->
      Lwt.return value
  | Some (Ready _) | None -> start_load cache key

open Lwt.Infix

let () =
  let clock = ref 0. in
  let calls = Hashtbl.create 4 in
  let load key =
    let count = 1 + Option.value ~default:0 (Hashtbl.find_opt calls key) in
    Hashtbl.replace calls key count;
    Printf.printf "Loading %s (attempt %d)\n%!" key count;
    Lwt_unix.sleep 0.05 >>= fun () ->
    if key = "fragile" && count = 1 then
      Lwt.fail (Failure "temporary error")
    else
      Lwt.return (Printf.sprintf "%s description, version %d" key count)
  in
  let cache = Description_cache.create ~ttl:10. ~now:(fun () -> !clock) ~load in
  let program =
    let first = Description_cache.get cache "book" in
    let second = Description_cache.get cache "book" in
    Lwt.both first second >>= fun (a, b) ->
    Printf.printf "Concurrent results: %s; %s\n%!" a b;
    Description_cache.get cache "book" >>= fun cached ->
    Printf.printf "Cached: %s\n%!" cached;
    clock := 10.;
    Description_cache.get cache "book" >>= fun refreshed ->
    Printf.printf "After expiry: %s\n%!" refreshed;
    Lwt.catch
      (fun () -> Description_cache.get cache "fragile" >|= fun _ -> ())
      (fun exn ->
        Printf.printf "First fragile request failed: %s\n%!" (Printexc.to_string exn);
        Lwt.return_unit)
    >>= fun () ->
    Description_cache.get cache "fragile" >|= fun recovered ->
    Printf.printf "Retry succeeded: %s\n%!" recovered
  in
  Lwt_main.run program

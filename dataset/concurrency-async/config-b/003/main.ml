open Lwt.Infix

exception Load_failed

let demo () =
  let clock = ref 0. in
  let attempts = Hashtbl.create 4 in
  let count key =
    Option.value (Hashtbl.find_opt attempts key) ~default:0
  in
  let load key =
    let attempt = count key + 1 in
    Hashtbl.replace attempts key attempt;
    Printf.printf "Caricamento %s, tentativo %d\n%!" key attempt;
    Lwt_unix.sleep 0.02 >>= fun () ->
    if key = "fragile" && attempt = 1 then Lwt.fail Load_failed
    else Lwt.return (Printf.sprintf "Descrizione %s #%d" key attempt)
  in
  let cache =
    Description_cache.create ~ttl:5. ~now:(fun () -> !clock) ~load
  in
  let get = Description_cache.get cache in
  (* Le due richieste vengono avviate prima di attenderne il risultato. *)
  let first = get "libro" in
  let second = get "libro" in
  Lwt.both first second >>= fun (a, b) ->
  assert (a = b && count "libro" = 1);
  Printf.printf "Richieste simultanee: %s / %s\n%!" a b;
  clock := 4.;
  get "libro" >>= fun cached ->
  assert (cached = a && count "libro" = 1);
  Printf.printf "Prima della scadenza: risultato dalla cache\n%!";
  (* Il primo caricamento è terminato al tempo logico 0.
     A 5 il valore è scaduto, anche per uguaglianza. *)
  clock := 5.;
  get "libro" >>= fun refreshed ->
  assert (count "libro" = 2 && refreshed <> a);
  Printf.printf "Alla scadenza: %s\n%!" refreshed;
  let failed_first = get "fragile" in
  let failed_second = get "fragile" in
  let expect_failure promise =
    Lwt.catch
      (fun () ->
        promise >>= fun _ ->
        Lwt.fail (Failure "Era atteso Load_failed"))
      (function
        | Load_failed -> Lwt.return_unit
        | exn -> Lwt.fail exn)
  in
  Lwt.both (expect_failure failed_first) (expect_failure failed_second)
  >>= fun ((), ()) ->
  assert (count "fragile" = 1);
  Printf.printf "Errore condiviso dai due richiedenti\n%!";
  get "fragile" >>= fun recovered ->
  assert (count "fragile" = 2);
  Printf.printf "Nuovo tentativo riuscito: %s\n%!" recovered;
  Lwt.return_unit

let () = Lwt_main.run (demo ())

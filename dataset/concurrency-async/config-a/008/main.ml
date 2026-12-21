open Lwt.Infix

let () =
  let time = ref 0.0 in
  let calls = Hashtbl.create 4 in
  let load key =
    let count = 1 + Option.value ~default:0 (Hashtbl.find_opt calls key) in
    Hashtbl.replace calls key count;
    Printf.printf "Caricamento %s, tentativo %d\n%!" key count;
    Lwt_unix.sleep 0.05 >>= fun () ->
    if key = "errore" && count = 1 then
      Lwt.fail (Failure "caricamento fallito")
    else
      Lwt.return (Printf.sprintf "%s: descrizione %d" key count)
  in
  let cache = Description_cache.create ~ttl:10.0 ~now:(fun () -> !time) ~load in
  let show label value = Printf.printf "%s: %s\n%!" label value in
  let program =
    let first = Description_cache.get cache "prodotto" in
    let second = Description_cache.get cache "prodotto" in
    Lwt.both first second >>= fun (a, b) ->
    show "Richiesta simultanea 1" a;
    show "Richiesta simultanea 2" b;
    Description_cache.get cache "prodotto" >>= fun cached ->
    show "In cache" cached;
    time := 10.0;
    Description_cache.get cache "prodotto" >>= fun refreshed ->
    show "Dopo la scadenza" refreshed;
    Lwt.catch
      (fun () -> Description_cache.get cache "errore" >|= fun _ -> ())
      (fun exn -> Printf.printf "Errore: %s\n%!" (Printexc.to_string exn); Lwt.return_unit)
    >>= fun () ->
    Description_cache.get cache "errore" >|= fun recovered ->
    show "Nuovo tentativo" recovered
  in
  Lwt_main.run program

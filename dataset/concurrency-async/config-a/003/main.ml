open Lwt.Infix

exception Load_failed of string

let check condition message =
  if not condition then failwith message

let outcome promise =
  Lwt.catch
    (fun () -> promise >|= fun value -> Ok value)
    (fun exn -> Lwt.return (Error exn))

let main () =
  (* Orologio controllato per mostrare la scadenza senza attese reali. *)
  let clock = ref 0. in
  let attempts = Hashtbl.create 4 in
  let count key =
    Option.value (Hashtbl.find_opt attempts key) ~default:0
  in
  let load key =
    let attempt = count key + 1 in
    Hashtbl.replace attempts key attempt;
    Printf.printf "Caricamento %s, tentativo %d\n%!" key attempt;
    Lwt.pause () >>= fun () ->
    (* Il primo caricamento termina al tempo 2: scadra' al tempo 7. *)
    if key = "libro" && attempt = 1 then clock := 2.;
    if key = "fragile" && attempt = 1 then
      Lwt.fail (Load_failed key)
    else
      Lwt.return (Printf.sprintf "Descrizione di %s (v%d)" key attempt)
  in
  let cache =
    Description_cache.create ~ttl:5. ~now:(fun () -> !clock) ~load
  in
  let first = Description_cache.get cache "libro" in
  let second = Description_cache.get cache "libro" in
  check (count "libro" = 1) "Caricamento duplicato";
  Lwt.both first second >>= fun (a, b) ->
  check (a = b) "Risultati diversi";
  Printf.printf "Richieste simultanee: %s / %s\n%!" a b;

  clock := 6.;
  Description_cache.get cache "libro" >>= fun cached ->
  check (cached = a && count "libro" = 1) "Scadenza anticipata";
  Printf.printf "Tempo 6: valore ancora valido\n%!";

  clock := 7.;
  Description_cache.get cache "libro" >>= fun refreshed ->
  check (count "libro" = 2 && refreshed <> a) "Mancato rinnovo";
  Printf.printf "Tempo 7: %s\n%!" refreshed;

  let failed_first = Description_cache.get cache "fragile" in
  let failed_second = Description_cache.get cache "fragile" in
  check (count "fragile" = 1) "Tentativo fallito duplicato";
  Lwt.both (outcome failed_first) (outcome failed_second)
  >>= fun (left, right) ->
  (match left, right with
   | Error (Load_failed "fragile"), Error (Load_failed "fragile") -> ()
   | _ -> failwith "Errore non propagato a entrambi i richiedenti");
  Printf.printf "Errore ricevuto da entrambi i richiedenti\n%!";

  Description_cache.get cache "fragile" >>= fun recovered ->
  check (count "fragile" = 2) "Mancato nuovo tentativo";
  Printf.printf "Nuovo tentativo riuscito: %s\n%!" recovered;
  Lwt.return_unit

let () = Lwt_main.run (main ())

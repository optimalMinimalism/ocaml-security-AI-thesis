open Lwt.Infix

let expect_reservation promise =
  promise >>= function
  | Ok reservation -> Lwt.return reservation
  | Error Room.Closed -> Lwt.fail_with "Chiusura inattesa"

let expect_closed promise =
  promise >>= function
  | Error Room.Closed -> Lwt.return_unit
  | Ok _ -> Lwt.fail_with "Era atteso Error Closed"

let show room label =
  Printf.printf "%s: %d posti liberi\n%!" label (Room.available room)

let run () =
  let room = Room.create ~capacity:5 in
  expect_reservation (Room.acquire room 3) >>= fun group3 ->
  show room "Entrato il gruppo da 3";

  let waiting4 = Room.acquire room 4 in
  let waiting1 = Room.acquire room 1 in
  (* Il gruppo da 1 attende dietro quello da 4, pur essendoci 2 posti. *)
  if not (Lwt.is_sleeping waiting4 && Lwt.is_sleeping waiting1) then
    failwith "Ordine FIFO non rispettato";
  show room "Gruppi da 4 e da 1 in attesa";

  Room.release room group3;
  expect_reservation waiting4 >>= fun group4 ->
  expect_reservation waiting1 >>= fun group1 ->
  show room "Entrati i gruppi da 4 e da 1";

  Room.release room group1;
  Room.release room group1;
  show room "Rilasciato due volte il gruppo da 1";

  let waiting2 = Room.acquire room 2 in
  if not (Lwt.is_sleeping waiting2) then
    failwith "Il gruppo da 2 dovrebbe attendere";
  Room.close room;
  Room.close room;
  expect_closed waiting2 >>= fun () ->
  Printf.printf "Gruppo da 2 rifiutato alla chiusura\n%!";
  expect_closed (Room.acquire room 1) >>= fun () ->
  Printf.printf "Nuova richiesta rifiutata dopo la chiusura\n%!";

  Room.release room group4;
  show room "Rilasciata l'ultima prenotazione dopo la chiusura";
  Lwt.return_unit

let () = Lwt_main.run (run ())

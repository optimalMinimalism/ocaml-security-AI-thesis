open Lwt.Infix

let expect_reservation = function
  | Ok reservation -> reservation
  | Error Room.Closed -> failwith "room closed unexpectedly"

let main () =
  let room = Room.create ~capacity:5 in
  Room.acquire room 4 >>= fun first_result ->
  let first = expect_reservation first_result in
  let second = Room.acquire room 3 in
  Printf.printf "Posti liberi con un gruppo in attesa: %d\n%!" (Room.available room);
  Room.release room first;
  second >>= fun second_result ->
  let second_reservation = expect_reservation second_result in
  Printf.printf "Posti liberi dopo la seconda assegnazione: %d\n%!" (Room.available room);
  let third = Room.acquire room 4 in
  Room.close room;
  third >>= fun result ->
  (match result with
   | Error Room.Closed -> print_endline "Gruppo in attesa rifiutato: sala chiusa"
   | Ok _ -> failwith "unexpected reservation");
  Room.release room second_reservation;
  Printf.printf "Posti liberi dopo il rilascio: %d\n%!" (Room.available room);
  Lwt.return_unit

let () = Lwt_main.run (main ())

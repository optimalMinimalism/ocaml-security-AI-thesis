open Lwt.Infix

let expect_reservation = function
  | Ok reservation -> reservation
  | Error Room.Closed -> failwith "room unexpectedly closed"

let main () =
  let room = Room.create ~capacity:5 in
  Room.acquire room 4 >>= fun first_result ->
  let first = expect_reservation first_result in
  Printf.printf "First group seated; available: %d\n%!" (Room.available room);
  let second = Room.acquire room 3 in
  let third = Room.acquire room 2 in
  Printf.printf "Two groups waiting; available: %d\n%!" (Room.available room);
  Room.release room first;
  second >>= fun second_result ->
  let second_reservation = expect_reservation second_result in
  third >>= fun third_result ->
  let third_reservation = expect_reservation third_result in
  Printf.printf "Both waiting groups seated; available: %d\n%!" (Room.available room);
  let pending = Room.acquire room 1 in
  Room.close room;
  pending >>= fun result ->
  (match result with
   | Error Room.Closed -> print_endline "Waiting group rejected: room closed"
   | Ok _ -> failwith "waiting group unexpectedly seated");
  Room.release room second_reservation;
  Room.release room third_reservation;
  Printf.printf "After releasing reservations: %d seats available\n%!" (Room.available room);
  Lwt.return_unit

let () = Lwt_main.run (main ())

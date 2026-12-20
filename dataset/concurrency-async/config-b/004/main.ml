open Lwt.Infix

let expect_ok = function
  | Ok reservation -> reservation
  | Error Room.Closed -> failwith "Chiusura inattesa"

let expect_closed = function
  | Error Room.Closed -> ()
  | Ok _ -> failwith "Era atteso Closed"

let example () =
  let room = Room.create ~capacity:5 in
  Room.acquire room 4 >>= fun result ->
  let first = expect_ok result in
  let large = Room.acquire room 3 in
  let small = Room.acquire room 1 in
  (* Il gruppo da uno non scavalca quello da tre. *)
  assert (Lwt.is_sleeping large);
  assert (Lwt.is_sleeping small);
  assert (Room.available room = 1);
  Printf.printf "In coda: gruppi da 3 e da 1; liberi: %d\n%!"
    (Room.available room);
  Room.release room first;
  Room.release room first;
  large >>= fun result ->
  let second = expect_ok result in
  small >>= fun result ->
  let third = expect_ok result in
  assert (Room.available room = 1);
  let waiting = Room.acquire room 2 in
  assert (Lwt.is_sleeping waiting);
  Room.close room;
  Room.close room;
  waiting >>= fun result ->
  expect_closed result;
  Room.acquire room 1 >>= fun result ->
  expect_closed result;
  Printf.printf "Sala chiusa: gruppo in attesa rifiutato.\n%!";
  Room.release room second;
  Room.release room third;
  assert (Room.available room = 5);
  Printf.printf "Prenotazioni rilasciate dopo la chiusura; liberi: %d\n%!"
    (Room.available room);
  Lwt.return_unit

let () = Lwt_main.run (example ())

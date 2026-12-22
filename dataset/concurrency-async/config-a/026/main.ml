open Lwt.Infix

let string_of_outcome = function
  | Barrier.Passed -> "Passed"
  | Barrier.Timed_out -> "Timed_out"
  | Barrier.Closed -> "Closed"

let print_result participant (generation, outcome) =
  Lwt_io.printf "%s: generazione %d, %s\n"
    participant generation (string_of_outcome outcome)

let main () =
  let barrier = Barrier.create ~n:2 ~timeout:0.1 in
  let first = Barrier.attend barrier in
  let second = Barrier.attend barrier in
  (* La generazione 1 può ricevere arrivi prima che i partecipanti della
     generazione 0 abbiano osservato il proprio completamento. *)
  let third = Barrier.attend barrier in
  Lwt.join [
    first >>= print_result "A";
    second >>= print_result "B";
    third >>= print_result "C";
  ] >>= fun () ->
  let pending = Barrier.attend barrier in
  Barrier.close barrier;
  Barrier.close barrier;
  pending >>= print_result "D" >>= fun () ->
  Barrier.attend barrier >>= print_result "E"

let () = Lwt_main.run (main ())

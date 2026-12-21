open Lwt.Infix

let string_of_outcome = function
  | Barrier.Passed -> "Passed"
  | Barrier.Timed_out -> "Timed_out"
  | Barrier.Closed -> "Closed"

let print_result label promise =
  promise >|= fun (generation, outcome) ->
  Printf.printf "%s: generation %d, %s\n%!" label generation
    (string_of_outcome outcome)

let main () =
  let barrier = Barrier.create ~participants:2 ~timeout:0.1 in
  let first = Barrier.attend barrier in
  let second = Barrier.attend barrier in
  Lwt.join [print_result "first" first; print_result "second" second]
  >>= fun () ->
  print_result "third" (Barrier.attend barrier) >>= fun () ->
  Barrier.close barrier;
  Lwt.return_unit

let () = Lwt_main.run (main ())

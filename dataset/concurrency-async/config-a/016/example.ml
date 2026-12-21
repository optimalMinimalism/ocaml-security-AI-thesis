open Cycle_barrier
open Lwt.Infix

let show label promise =
  promise >|= fun (generation, outcome) ->
  let outcome = match outcome with
    | Barrier.Passed -> "Passed"
    | Barrier.Timed_out -> "Timed_out"
    | Barrier.Closed -> "Closed"
  in
  Printf.printf "%s: generation %d, %s\n%!" label generation outcome

let () =
  Lwt_main.run (
    let barrier = Barrier.create 2 0.1 in
    let first = Barrier.attend barrier in
    let second = Barrier.attend barrier in
    let third = Barrier.attend barrier in
    Lwt.join [show "first" first; show "second" second; show "third" third]
    >|= fun () -> Barrier.close barrier
  )

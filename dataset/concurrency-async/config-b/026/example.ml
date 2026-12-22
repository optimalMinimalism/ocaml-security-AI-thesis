open Lwt.Infix

let show label (generation, outcome) =
  let text =
    match outcome with
    | Barrier.Passed -> "Passed"
    | Barrier.Timed_out -> "Timed_out"
    | Barrier.Closed -> "Closed"
  in
  Printf.printf "%s: generazione %d, %s\n%!" label generation text

let main () =
  let barrier = Barrier.create ~n:2 ~timeout:0.1 in
  let first = Barrier.attend barrier in
  let second = Barrier.attend barrier in
  (* La generazione successiva può iniziare prima di attendere le promesse
     della precedente. Qui arriva un solo partecipante: scadrà. *)
  let third = Barrier.attend barrier in
  Lwt.both first second >>= fun (a, b) ->
  show "A" a;
  show "B" b;
  third >>= fun c ->
  show "C" c;
  Barrier.close barrier;
  Barrier.close barrier;
  Barrier.attend barrier >|= show "D"

let () = Lwt_main.run (main ())

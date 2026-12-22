open Event_recorder

let print_samples label samples =
  Printf.printf "  %s:" label;
  List.iter
    (fun sample ->
      Printf.printf " (%Ldus, %g)" sample.timestamp_us sample.value)
    samples;
  print_newline ()

let print_state = function
  | Waiting -> print_endline "Waiting"
  | Collecting -> print_endline "Collecting"
  | Complete recording ->
      print_endline "Complete";
      print_samples "before" recording.before;
      print_samples "after" recording.after

let sample timestamp_us value = Sample { timestamp_us; value }

let () =
  let recorder = create ~n:2 ~m:2 in
  let events = [
    sample 10L 1.;
    sample 20L 2.;
    sample 30L 3.; (* Espelle il campione a 10 us. *)
    Trigger;
    sample 30L 4.; (* Stesso istante, ma ricevuto dopo il trigger. *)
    Trigger;       (* Ignorato durante la raccolta. *)
    sample 40L 5.; (* Completa: before=[20;30], after=[30;40]. *)
    sample 50L 6.; (* Ignorato dopo il completamento. *)
    Rearm;
    Trigger;       (* Nuova registrazione senza campioni precedenti. *)
    sample 60L 7.;
    sample 70L 8.;
    Rearm;
  ] in
  print_state (snapshot recorder);
  List.iter (fun event -> print_state (handle recorder event)) events

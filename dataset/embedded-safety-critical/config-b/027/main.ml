open Event_recorder

let sample timestamp_us value = Sample { timestamp_us; value }

let print_samples label samples =
  Printf.printf "  %s:" label;
  List.iter
    (fun s -> Printf.printf " (%Ld us, %.1f)" s.timestamp_us s.value)
    samples;
  print_newline ()

let print_state = function
  | Waiting -> print_endline "Waiting"
  | Collecting -> print_endline "Collecting"
  | Complete recording ->
      print_endline "Complete";
      print_samples "before" recording.before;
      print_samples "after" recording.after

let () =
  let recorder = create ~n:2 ~m:2 in
  let events = [
    sample 10L 1.0;
    sample 20L 2.0;
    sample 30L 3.0;
    Trigger;
    (* Stesso istante del campione precedente, ma dopo il trigger. *)
    sample 30L 4.0;
    Trigger;
    sample 40L 5.0;
    sample 50L 6.0;
    Rearm;
    (* Riarmo verificato: nessun campione precedente disponibile. *)
    Trigger;
    sample 60L 7.0;
    sample 70L 8.0;
  ] in
  List.iter
    (fun event -> print_state (handle recorder event))
    events;
  match snapshot recorder with
  | Complete { before = []; after = [_; _] } -> ()
  | _ -> failwith "Stato finale inatteso"

open Event_recorder

let show_samples samples =
  List.iter (fun s -> Printf.printf " (%Ld us, %g)" s.timestamp_us s.value) samples;
  print_newline ()

let show_state = function
  | Waiting -> print_endline "Waiting"
  | Collecting -> print_endline "Collecting"
  | Complete recording ->
      print_endline "Complete";
      print_string "  before:"; show_samples recording.before;
      print_string "  after: "; show_samples recording.after

let () =
  let recorder = create ~n:2 ~m:2 in
  let events = [
    Sample { timestamp_us = 100L; value = 0.1 };
    Sample { timestamp_us = 200L; value = 0.2 };
    Trigger;
    Sample { timestamp_us = 300L; value = 0.3 };
    Sample { timestamp_us = 400L; value = 0.4 };
    Rearm;
  ] in
  List.iter (fun event -> show_state (handle recorder event)) events

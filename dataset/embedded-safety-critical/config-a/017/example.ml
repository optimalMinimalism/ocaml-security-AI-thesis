(* Run with: dune exec ./example.exe *)
open Event_recorder

let show = function
  | Waiting -> print_endline "Waiting"
  | Collecting -> print_endline "Collecting"
  | Complete { before; after } ->
      let print_samples label samples =
        Printf.printf "%s:" label;
        List.iter (fun s -> Printf.printf " (%Ld, %.1f)" s.timestamp_us s.value) samples;
        print_newline ()
      in
      print_endline "Complete";
      print_samples "before" before;
      print_samples "after" after

let () =
  let recorder = create ~n:2 ~m:2 in
  let events = [
    Sample { timestamp_us = 1L; value = 1.0 };
    Sample { timestamp_us = 2L; value = 2.0 };
    Trigger;
    Sample { timestamp_us = 3L; value = 3.0 };
    Sample { timestamp_us = 4L; value = 4.0 };
    Rearm;
  ] in
  List.iter (fun event -> show (handle recorder event)) events

let print_move (move : Distributor.move) =
  Printf.printf "%s -> %s" move.source move.destination

let () =
  if Array.length Sys.argv <> 5 then (
    Printf.eprintf "Usage: %s INPUT DEST1 DEST2 START_INDEX\n" Sys.argv.(0);
    exit 2
  );
  let input = Sys.argv.(1) in
  let destinations = [Sys.argv.(2); Sys.argv.(3)] in
  let start_index = int_of_string Sys.argv.(4) in
  print_endline "Preview:";
  Distributor.preview ~input ~destinations ~start_index
  |> List.iter (fun move -> print_move move; print_newline ());
  print_endline "Execution:";
  let result = Distributor.execute ~input ~destinations ~start_index in
  List.iter (fun (outcome : Distributor.outcome) ->
    print_move outcome.move;
    (match outcome.status with
     | Distributor.Moved -> print_endline " [moved]"
     | Distributor.Conflict -> print_endline " [conflict]"
     | Distributor.Error message -> Printf.printf " [error: %s]\n" message)
  ) result.outcomes;
  Printf.printf "Next index: %d\n" result.next_index

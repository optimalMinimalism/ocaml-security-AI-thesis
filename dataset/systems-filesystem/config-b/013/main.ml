open Distributor

let print_assignment label (item : assignment) =
  Printf.printf "%s [%d] %s -> %s\n"
    label item.destination_index item.source item.destination

let () =
  if Array.length Sys.argv < 5 then begin
    Printf.eprintf "Usage: %s preview|execute INPUT START_INDEX DEST [DEST ...]\n" Sys.argv.(0);
    exit 2
  end;
  try
    let mode = Sys.argv.(1) in
    let input = Sys.argv.(2) in
    let start_index = int_of_string Sys.argv.(3) in
    let destinations = Array.to_list (Array.sub Sys.argv 4 (Array.length Sys.argv - 4)) in
    match mode with
    | "preview" ->
        List.iter (print_assignment "preview")
          (preview ~input ~destinations ~start_index)
    | "execute" ->
        let result = execute ~input ~destinations ~start_index in
        List.iter
          (function
            | Moved item -> print_assignment "moved" item
            | Conflict item -> print_assignment "conflict" item
            | Error (item, message) ->
                print_assignment "error" item;
                Printf.printf "  %s\n" message)
          result.outcomes;
        Printf.printf "next_index: %d\n" result.next_index
    | _ ->
        Printf.eprintf "Mode must be preview or execute\n";
        exit 2
  with
  | Invalid_argument message | Failure message | Sys_error message ->
      Printf.eprintf "Error: %s\n" message; exit 1
  | Unix.Unix_error (error, operation, argument) ->
      Printf.eprintf "Error: %s(%s): %s\n" operation argument (Unix.error_message error);
      exit 1

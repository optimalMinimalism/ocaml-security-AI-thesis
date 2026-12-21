open Stack_check

let string_of_kind = function
  | Sequential -> "sequenziale"
  | Unconditional_jump -> "salto"
  | Conditional_jump -> "salto condizionale"
  | Conditional_fallthrough -> "prosecuzione condizionale"

let print_contribution { origin; height } =
  match origin with
  | Entry -> Printf.printf "    ingresso: altezza %d\n" height
  | Incoming edge ->
      Printf.printf "    %d -> %d (%s): altezza %d\n"
        edge.source edge.target (string_of_kind edge.kind) height

let print_report name report =
  Printf.printf "--- %s ---\n" name;
  Array.iteri (fun i state ->
    match state with
    | Unreached -> Printf.printf "%d: nessuna altezza verificata\n" i
    | Known height -> Printf.printf "%d: altezza %d\n" i height
    | Conflict _ -> Printf.printf "%d: conflitto\n" i
  ) report.states;
  List.iter (function
    | Stack_underflow { index; required; available } ->
        Printf.printf "%d: underflow (richiesti %d, disponibili %d)\n" index required available
    | Inconsistent_heights { index; contributions } ->
        Printf.printf "%d: altezze incompatibili\n" index;
        List.iter print_contribution contributions
    | Fallthrough_out_of_bounds { index } ->
        Printf.printf "%d: prosecuzione oltre il programma\n" index
  ) report.diagnostics;
  Printf.printf "Irraggiungibili:";
  List.iter (Printf.printf " %d") report.unreachable;
  Printf.printf "\n";
  match report.max_height with
  | Some height -> Printf.printf "Altezza massima: %d\n" height
  | None -> Printf.printf "Altezza massima: non disponibile\n"

let () =
  let accepted = [| Push 2; Push 3; Add; Return |] in
  let conflict = [|
    Push 0;
    Jump_if_zero 4;
    Push 1;
    Jump 5;
    Jump 5;
    Return
  |] in
  print_report "accettato" (check accepted);
  print_report "confluenza incompatibile" (check conflict)

open Stack_check

let string_of_kind = function
  | Sequential -> "sequenziale"
  | Unconditional_jump -> "salto"
  | Conditional_taken -> "condizionale preso"
  | Conditional_fallthrough -> "condizionale non preso"

let print_contribution { origin; height } =
  match origin with
  | Entry -> Printf.printf "    ingresso virtuale: altezza %d\n" height
  | Incoming { source; target; kind } ->
      Printf.printf "    %d -> %d (%s): altezza %d\n"
        source target (string_of_kind kind) height

let print_report name code =
  let report = check code in
  Printf.printf "\n%s\n" name;
  Array.iteri
    (fun index state ->
      let text = match state with
        | Unreached -> "non raggiunto dall'analisi numerica"
        | Known height -> Printf.sprintf "altezza %d" height
        | Conflict -> "conflitto"
      in
      Printf.printf "  %d: %s\n" index text)
    report.states;
  List.iter
    (function
      | Underflow { index; required; available } ->
          Printf.printf "  Errore a %d: richiesti %d, disponibili %d\n"
            index required available
      | Inconsistent_height { index; incoming } ->
          Printf.printf "  Errore a %d: altezze diverse\n" index;
          List.iter print_contribution incoming
      | Fallthrough_past_end { index } ->
          Printf.printf "  Errore a %d: prosecuzione oltre la fine\n" index)
    report.diagnostics;
  Printf.printf "  Irraggiungibili: [%s]\n"
    (String.concat "; " (List.map string_of_int report.unreachable));
  match report.max_height with
  | Some height -> Printf.printf "  Altezza massima: %d\n" height
  | None -> Printf.printf "  Altezza massima: assente\n"

let () =
  print_report "Frammento accettato"
    [| Push 10; Push 20; Add; Return |];
  print_report "Confluenza incompatibile all'indice 5"
    [| Push 0;
       Jump_if_zero 4;
       Push 10;
       Jump 5;
       Jump 5;
       Push 99;
       Return |]

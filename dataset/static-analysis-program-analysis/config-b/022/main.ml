open Stack_check

let string_of_kind = function
  | Sequential -> "sequenziale"
  | Unconditional_jump -> "salto"
  | Conditional_taken -> "condizionale preso"
  | Conditional_fallthrough -> "condizionale non preso"

let print_contribution contribution =
  match contribution.incoming with
  | Entry -> Printf.printf "    ingresso: altezza %d\n" contribution.height
  | Via edge ->
      Printf.printf "    %d -> %d (%s): altezza %d\n"
        edge.source edge.target (string_of_kind edge.kind) contribution.height

let print_report name report =
  Printf.printf "=== %s ===\n" name;
  Array.iteri
    (fun index state ->
      let text =
        match state with
        | Unreached -> "nessun contributo numerico"
        | Known height -> string_of_int height
        | Conflict -> "conflitto"
      in
      Printf.printf "ingresso[%d] = %s\n" index text)
    report.heights;
  List.iter
    (function
      | Underflow { index; required; available } ->
          Printf.printf "errore[%d]: richiesti %d elementi, disponibili %d\n"
            index required available
      | Height_conflict { index; contributions } ->
          Printf.printf "errore[%d]: altezze diverse in confluenza\n" index;
          List.iter print_contribution contributions
      | Fallthrough_out_of_bounds { index } ->
          Printf.printf "errore[%d]: prosecuzione oltre l'array\n" index)
    report.diagnostics;
  Printf.printf "irraggiungibili: [%s]\n"
    (String.concat "; " (List.map string_of_int report.unreachable));
  Printf.printf "massimo: %s\n\n"
    (match report.max_height with
     | None -> "assente"
     | Some height -> string_of_int height)

let () =
  let accepted = [| Push 10; Push 20; Add; Return |] in
  let conflicting =
    [| Push 0;
       Jump_if_zero 4;
       Push 7;
       Jump 6;
       Push 8;
       Push 9;
       Return |]
  in
  let good = check accepted in
  let bad = check conflicting in
  assert (good.diagnostics = []);
  assert (good.max_height = Some 2);
  assert (bad.heights.(6) = Conflict);
  assert (bad.max_height = None);
  print_report "frammento accettato" good;
  print_report "confluenza incompatibile" bad

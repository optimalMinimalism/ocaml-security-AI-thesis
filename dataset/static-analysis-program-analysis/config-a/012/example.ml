open Stack_check

let string_of_edge_kind = function
  | Sequential -> "sequential"
  | Jump_edge -> "jump"
  | Conditional_jump -> "conditional jump"
  | Conditional_fallthrough -> "conditional fallthrough"

let print_contribution c =
  match c.edge with
  | None -> Printf.printf " entry: %d" c.height
  | Some e -> Printf.printf " %d->%d (%s): %d" e.source e.target
      (string_of_edge_kind e.kind) c.height

let show name code =
  let r = check code in
  Printf.printf "%s\n" name;
  Array.iteri (fun i state ->
    match state with
    | Unreached -> Printf.printf "  %d: no established height\n" i
    | Known h -> Printf.printf "  %d: height %d\n" i h
    | Conflict cs ->
        Printf.printf "  %d: conflict" i;
        List.iter print_contribution cs;
        print_newline ()) r.states;
  List.iter (function
    | Underflow { index; required; available } ->
        Printf.printf "  underflow at %d: need %d, have %d\n" index required available
    | Height_conflict { index; contributions } ->
        Printf.printf "  conflict at %d:" index;
        List.iter print_contribution contributions;
        print_newline ()
    | Falls_off_end { index } -> Printf.printf "  falls off end at %d\n" index
  ) r.diagnostics;
  Printf.printf "  unreachable:";
  List.iter (Printf.printf " %d") r.unreachable;
  Printf.printf "\n  maximum: %s\n\n"
    (match r.max_height with None -> "unavailable" | Some h -> string_of_int h)

let () =
  show "Accepted" [| Push 2; Push 3; Add; Return |];
  show "Conflicting heights"
    [| Push 0; Jump_if_zero 4; Push 1; Jump 5; Jump 5; Return |]

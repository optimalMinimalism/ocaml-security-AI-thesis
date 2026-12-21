open Type_alias

let rec show = function
  | Int -> "int"
  | Bool -> "bool"
  | Param p -> "'" ^ p
  | Product ts -> "(" ^ String.concat " * " (List.map show ts) ^ ")"
  | List t -> show t ^ " list"
  | Arrow (a, b) -> "(" ^ show a ^ " -> " ^ show b ^ ")"
  | Alias (n, _) -> n

let show_error d =
  let message = match d.error with
    | Unknown_alias n -> "alias sconosciuto: " ^ n
    | Wrong_arity { name; expected; actual } ->
        Printf.sprintf "%s: attesi %d argomenti, ricevuti %d" name expected actual
    | Unbound_parameter p -> "parametro non dichiarato: " ^ p
    | Cycle path -> "ciclo: " ^ String.concat " -> " path
  in
  Printf.sprintf "%s (catena: %s)" message (String.concat " -> " d.chain)

let () =
  let declarations = [
    { name = "pair"; params = ["a"]; body = Product [Param "a"; Param "a"] };
    { name = "left"; params = []; body = Alias ("right", []) };
    { name = "right"; params = []; body = Alias ("left", []) };
  ] in
  let diagnostics, results = normalize declarations [Alias ("pair", [Int]); Alias ("left", [])] in
  List.iter (fun d -> Printf.printf "Dichiarazione: %s\n" (show_error d)) diagnostics;
  List.iter (function
    | Ok t -> Printf.printf "Risultato: %s\n" (show t)
    | Error d -> Printf.printf "Errore: %s\n" (show_error d)
  ) results

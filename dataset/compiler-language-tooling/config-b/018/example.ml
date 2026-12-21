open Type_alias

let rec string_of_typ = function
  | Int -> "int"
  | Bool -> "bool"
  | Param p -> "'" ^ p
  | Product ts -> "(" ^ String.concat " * " (List.map string_of_typ ts) ^ ")"
  | List t -> string_of_typ t ^ " list"
  | Arrow (a, b) -> "(" ^ string_of_typ a ^ " -> " ^ string_of_typ b ^ ")"
  | Alias (name, args) ->
      name ^ "<" ^ String.concat ", " (List.map string_of_typ args) ^ ">"

let string_of_diagnostic d =
  let message =
    match d.kind with
    | Unknown_alias -> "unknown alias " ^ d.name
    | Arity_mismatch { expected; actual } ->
        Printf.sprintf "alias %s expects %d arguments, got %d" d.name expected actual
    | Undeclared_parameter -> "undeclared parameter " ^ d.name
    | Cyclic_alias path -> "cycle: " ^ String.concat " -> " path
  in
  message ^ " (chain: " ^ String.concat " -> " d.chain ^ ")"

let () =
  let declarations = [
    { name = "Pair"; params = ["a"]; body = Product [Param "a"; Param "a"] };
    { name = "A"; params = []; body = Alias ("B", []) };
    { name = "B"; params = []; body = Alias ("A", []) };
  ] in
  let diagnostics, results =
    normalize declarations [Alias ("Pair", [Int]); Alias ("A", [])]
  in
  List.iter (fun d -> Printf.printf "Declaration: %s\n" (string_of_diagnostic d)) diagnostics;
  List.iteri
    (fun i result ->
      match result with
      | Ok t -> Printf.printf "Request %d: %s\n" (i + 1) (string_of_typ t)
      | Error d -> Printf.printf "Request %d: %s\n" (i + 1) (string_of_diagnostic d))
    results

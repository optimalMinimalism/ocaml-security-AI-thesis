open Type_alias

let rec show_type = function
  | Int -> "int"
  | Bool -> "bool"
  | Param name -> "'" ^ name
  | Product types ->
      "(" ^ String.concat " * " (List.map show_type types) ^ ")"
  | List typ -> "(" ^ show_type typ ^ ") list"
  | Arrow (argument, result) ->
      "(" ^ show_type argument ^ " -> " ^ show_type result ^ ")"
  | Alias (name, arguments) ->
      name ^ "[" ^ String.concat ", " (List.map show_type arguments) ^ "]"

let show_diagnostic (diagnostic : diagnostic) =
  let reason =
    match diagnostic.kind with
    | Unknown_alias -> "alias sconosciuto"
    | Undeclared_parameter -> "parametro non dichiarato"
    | Wrong_arity { expected; actual } ->
        Printf.sprintf "arita attesa %d, ricevuta %d" expected actual
    | Cyclic_dependency path ->
        "ciclo: " ^ String.concat " -> " path
  in
  Printf.sprintf "%s: %s (catena: %s)"
    diagnostic.name reason (String.concat " -> " diagnostic.chain)

let () =
  let declarations = [
    { name = "Pair"; parameters = ["a"];
      body = Product [Param "a"; Param "a"] };
    { name = "A"; parameters = []; body = Alias ("B", []) };
    { name = "B"; parameters = []; body = Alias ("A", []) };
  ] in
  let requests = [
    Alias ("Pair", [List Int]);
    Alias ("A", []);
    Alias ("Pair", [Param "free"]);
    Arrow (Bool, Int);
  ] in
  let diagnostics, results = normalize declarations requests in
  List.iter
    (fun diagnostic ->
      Printf.printf "Dichiarazione: %s\n" (show_diagnostic diagnostic))
    diagnostics;
  List.iteri
    (fun i result ->
      match result with
      | Ok typ -> Printf.printf "Richiesta %d: %s\n" (i + 1) (show_type typ)
      | Error diagnostic ->
          Printf.printf "Richiesta %d: ERRORE %s\n"
            (i + 1) (show_diagnostic diagnostic))
    results

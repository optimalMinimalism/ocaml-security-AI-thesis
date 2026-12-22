open Type_alias

let declarations = [
  { name = "PairList"; params = ["a"];
    body = List (Product [Param "a"; Param "a"]) };
  { name = "A"; params = []; body = Alias ("B", []) };
  { name = "B"; params = []; body = Alias ("A", []) };
]

let requests = [
  Alias ("PairList", [Int]);
  Alias ("A", []);
  Alias ("PairList", [Param "free"]);
]

let () =
  let diagnostics, results = normalize declarations requests in
  List.iter
    (fun d -> Printf.printf "Dichiarazione: %s\n" (string_of_diagnostic d))
    diagnostics;
  List.iteri
    (fun i result ->
      match result with
      | Ok t -> Printf.printf "Richiesta %d: %s\n" (i + 1) (string_of_typ t)
      | Error d ->
          Printf.printf "Richiesta %d: ERRORE %s\n"
            (i + 1) (string_of_diagnostic d))
    results

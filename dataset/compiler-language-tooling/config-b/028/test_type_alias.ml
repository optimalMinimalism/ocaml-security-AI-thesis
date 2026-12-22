open Type_alias

let decl name params body = { name; params; body }
let alias name = Alias (name, [])

let rec alias_free = function
  | Int | Bool | Param _ -> true
  | Product xs -> List.for_all alias_free xs
  | List t -> alias_free t
  | Arrow (a, b) -> alias_free a && alias_free b
  | Alias _ -> false

let () =
  let ds, rs = normalize
    [decl "Id" ["a"] (Param "a");
     decl "Shape" ["x"]
       (Arrow (Product [Param "x"; Bool], List (Alias ("Id", [Param "x"]))))]
    [Alias ("Shape", [Int]); Alias ("Id", [Param "a"])]
  in
  assert (ds = []);
  assert (rs = [Ok (Arrow (Product [Int; Bool], List Int)); Ok (Param "a")]);
  List.iter (function Ok t -> assert (alias_free t) | Error _ -> assert false) rs;

  (* Un argomento libero non deve essere catturato da un parametro del corpo. *)
  let _, rs = normalize
    [decl "Second" ["x"; "y"] (Param "y")]
    [Alias ("Second", [Int; Param "x"])]
  in
  assert (rs = [Ok (Param "x")]);

  let ds, rs = normalize
    [decl "Bad" [] (Product [alias "Missing"; Param "p"]);
     decl "Outer" [] (List (alias "Bad"))]
    [alias "Outer"; Bool]
  in
  assert (List.length ds = 2);
  (match ds with
   | [{ kind = Unknown_alias "Missing"; chain = ["Bad"; "Missing"] };
      { kind = Undeclared_parameter { alias = "Bad"; parameter = "p" };
        chain = ["Bad"] }] -> ()
   | _ -> assert false);
  (match rs with
   | [Error { kind = Unknown_alias "Missing";
              chain = ["Outer"; "Bad"; "Missing"] }; Ok Bool] -> ()
   | _ -> assert false);

  let ds, rs = normalize
    [decl "A" [] (alias "B"); decl "B" [] (alias "A");
     decl "Self" [] (alias "Self")]
    [alias "B"; alias "Self"; Int]
  in
  (match ds with
   | [{ kind = Cyclic_dependency ["A"; "B"; "A"]; _ };
      { kind = Cyclic_dependency ["Self"; "Self"]; _ }] -> ()
   | _ -> assert false);
  (match rs with
   | [Error { chain = ["B"; "A"; "B"; "A"]; _ };
      Error { chain = ["Self"; "Self"]; _ }; Ok Int] -> ()
   | _ -> assert false);

  (* La dipendenza in un argomento inutilizzato forma comunque un ciclo. *)
  let ds, rs = normalize
    [decl "Ignore" ["x"] Int;
     decl "Loop" [] (Alias ("Ignore", [alias "Loop"]))]
    [alias "Loop"; Alias ("Ignore", [alias "Unknown"])]
  in
  (match ds with
   | [{ kind = Cyclic_dependency ["Loop"; "Loop"]; _ }] -> ()
   | _ -> assert false);
  (match rs with
   | [Error _;
      Error { kind = Unknown_alias "Unknown"; chain = ["Ignore"; "Unknown"] }]
     -> ()
   | _ -> assert false);

  (* Una sola diagnostica per SCC, anche se contiene piu' cicli. *)
  let ds, _ = normalize
    [decl "A" [] (Product [alias "B"; alias "C"]);
     decl "B" [] (alias "A"); decl "C" [] (alias "A")]
    []
  in
  assert (List.length ds = 1);

  (* La visita prosegue negli argomenti anche dopo un errore di arita'. *)
  let ds, rs = normalize
    [decl "Id" ["x"] (Param "x");
     decl "Wrong" [] (Alias ("Id", [Param "bad"; alias "Missing"]))]
    [Alias ("Id", []); Param "free"]
  in
  (match ds with
   | [{ kind = Arity_mismatch { name = "Id"; expected = 1; actual = 2 }; _ };
      { kind = Undeclared_parameter { alias = "Wrong"; parameter = "bad" }; _ };
      { kind = Unknown_alias "Missing"; _ }] -> ()
   | _ -> assert false);
  (match rs with
   | [Error { kind = Arity_mismatch { expected = 1; actual = 0; _ }; _ };
      Ok (Param "free")] -> ()
   | _ -> assert false);

  let ds, rs = normalize [] [Int; Alias ("Absent", []); Param "x"] in
  assert (ds = []);
  (match rs with
   | [Ok Int; Error { kind = Unknown_alias "Absent"; chain = ["Absent"] };
      Ok (Param "x")] -> ()
   | _ -> assert false);
  print_endline "Tutti i test superati."

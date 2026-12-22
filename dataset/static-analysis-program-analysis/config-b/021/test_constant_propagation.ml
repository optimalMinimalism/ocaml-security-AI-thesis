open Constant_propagation

let check condition message = if not condition then failwith message

let state_of result id =
  List.find (fun s -> s.block_id = id) result.states

let block_of result id =
  List.find (fun b -> b.id = id) result.simplified.blocks

let value state name =
  match state with
  | Unreachable -> failwith "Stato raggiungibile atteso"
  | Reachable env -> String_map.find name env

let test_sequential () =
  let p = {
    entry = "e";
    variables = ["x"; "y"; "z"];
    blocks = [
      { id = "e";
        instructions = [
          Assign ("x", Operand (Lit max_int));
          Assign ("x", Add (Var "x", Lit 1));
          Assign ("y", Operand (Var "x"));
          Assign ("z", Sub (Var "y", Lit 1));
        ];
        terminator = Return (Var "z") };
    ];
  } in
  let r = analyze p in
  let wrapped = max_int + 1 in
  check (value (state_of r "e").out_state "y" = Constant wrapped)
    "Overflow o copia errati";
  check ((block_of r "e").instructions = [
    Assign ("x", Operand (Lit max_int));
    Assign ("x", Operand (Lit wrapped));
    Assign ("y", Operand (Lit wrapped));
    Assign ("z", Operand (Lit (wrapped - 1)));
  ]) "Riscrittura non sequenziale";
  check ((block_of r "e").terminator = Return (Lit (wrapped - 1)))
    "Return non semplificato"

let test_diamond () =
  let p = {
    entry = "e";
    variables = ["p"; "x"; "same"];
    blocks = [
      { id = "e"; instructions = [];
        terminator = Branch_eq (Lit 1, Lit 1, "fork", "dead") };
      { id = "fork"; instructions = [];
        terminator = Branch_eq (Var "p", Lit 0, "a", "b") };
      { id = "a";
        instructions = [Assign ("x", Operand (Lit 1));
                        Assign ("same", Operand (Lit 7))];
        terminator = Jump "join" };
      { id = "b";
        instructions = [Assign ("x", Operand (Lit 2));
                        Assign ("same", Operand (Lit 7))];
        terminator = Jump "join" };
      { id = "dead";
        instructions = [Assign ("same", Operand (Lit 99))];
        terminator = Jump "join" };
      { id = "join"; instructions = []; terminator = Return (Var "x") };
    ];
  } in
  let r = analyze p in
  check (r.unreachable_blocks = ["dead"]) "Raggiungibilita' errata";
  check ((state_of r "dead").in_state = Unreachable) "Fondo errato";
  check ((state_of r "dead").out_state = Unreachable) "Uscita fondo errata";
  check (value (state_of r "join").in_state "x" = Unknown)
    "Costanti discordanti non unite";
  check (value (state_of r "join").in_state "same" = Constant 7)
    "Contributo irraggiungibile incluso o costante persa";
  check ((block_of r "e").terminator = Jump "fork") "Salto non risolto";
  check (List.length r.simplified.blocks = 5) "Blocco morto conservato"

let test_loop () =
  let p = {
    entry = "e";
    variables = ["n"];
    blocks = [
      { id = "e"; instructions = [Assign ("n", Operand (Lit 0))];
        terminator = Jump "header" };
      { id = "header"; instructions = [];
        terminator = Branch_eq (Var "n", Lit 0, "body", "exit") };
      { id = "body"; instructions = [Assign ("n", Operand (Lit 1))];
        terminator = Jump "header" };
      { id = "exit"; instructions = []; terminator = Return (Var "n") };
    ];
  } in
  let r = analyze p in
  check (r.unreachable_blocks = []) "Nuovo arco del ciclo non visitato";
  check (value (state_of r "header").in_state "n" = Unknown)
    "Punto fisso del ciclo errato";
  check (value (state_of r "exit").in_state "n" = Unknown)
    "Uscita del ciclo errata"

let test_entry_backedge () =
  let p = {
    entry = "e";
    variables = ["x"];
    blocks = [
      { id = "e"; instructions = [];
        terminator = Branch_eq (Var "x", Lit 0, "body", "exit") };
      { id = "body"; instructions = [Assign ("x", Operand (Lit 0))];
        terminator = Jump "e" };
      { id = "exit"; instructions = []; terminator = Return (Var "x") };
    ];
  } in
  let r = analyze p in
  check (value (state_of r "e").in_state "x" = Unknown)
    "Ingresso esterno perso su un arco di ritorno"

let () =
  test_sequential ();
  test_diamond ();
  test_loop ();
  test_entry_backedge ();
  print_endline "Tutti i test superati."

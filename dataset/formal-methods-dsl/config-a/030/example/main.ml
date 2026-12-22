open Configurator

let model = {|feature A;
feature B;
feature C;
constraint implies: A -> B;
constraint excludes: !(B && C);
default A = true;
|}

let evidence = function
  | Solver.Constraint label -> "constraint:" ^ label
  | Solver.Choice c -> Printf.sprintf "choice:%d(%s=%b)" c.id c.feature c.value

let reason es = String.concat ", " (List.map evidence es)
let assignment a = String.concat ", "
  (List.map (fun (n,v) -> Printf.sprintf "%s=%b" n v) a)

let show_snapshot (s : Session.snapshot) =
  List.iter (fun (name,c) ->
    match c with
    | Session.Explicit choice ->
        Printf.printf "  %s=%b Explicit choice:%d\n" name choice.value choice.id
    | Session.Forced (v,es) ->
        Printf.printf "  %s=%b Derived [%s]\n" name v (reason es)
    | Session.Free -> Printf.printf "  %s libero\n" name) s.classifications;
  Printf.printf "  Proposta: %s (%d configurazioni compatibili)\n"
    (assignment s.proposal) s.compatible_count

let show_response = function
  | Session.Updated s -> print_endline "Aggiornamento riuscito"; show_snapshot s
  | Session.Unchanged s -> print_endline "Nessun effetto"; show_snapshot s
  | Session.Inspected s -> show_snapshot s
  | Session.Incomplete names -> Printf.printf "Export incompleto: %s\n" (String.concat ", " names)
  | Session.Exported values ->
      print_endline "Export riuscito:";
      List.iter (fun (v : Session.exported_value) ->
        let source = match v.provenance with
          | Session.Explicit_value id -> Printf.sprintf "Explicit choice:%d" id
          | Session.Derived es -> "Derived [" ^ reason es ^ "]" in
        Printf.printf "  %s=%b %s\n" v.feature v.value source) values
  | Session.Rejected (Session.Incompatible { candidate; core }) ->
      Printf.printf "Respinta choice:%d: [%s]\n" candidate.id (reason core)
  | Session.Rejected (Session.Unknown_feature n) -> Printf.printf "Feature sconosciuta: %s\n" n
  | Session.Rejected (Session.No_explicit_choice n) -> Printf.printf "Nessuna scelta: %s\n" n
  | Session.Rejected Session.No_history -> print_endline "Storia vuota"

let () =
  match Session.create model with
  | Error (Session.Diagnostics _) -> failwith "Errore nel modello dimostrativo"
  | Error (Session.Inconsistent_model es) -> failwith (reason es)
  | Ok initial ->
      let commands = [
        "Inspect", Session.Inspect;
        "Choose(A,true)", Session.Choose ("A", true);
        "Choose(C,true)", Session.Choose ("C", true);
        "Remove(A)", Session.Remove "A";
        "Undo", Session.Undo;
        "Export", Session.Export;
      ] in
      ignore (List.fold_left (fun state (label,cmd) ->
        Printf.printf "\n> %s\n" label;
        let next,response = Session.apply state cmd in
        show_response response;
        next) initial commands)

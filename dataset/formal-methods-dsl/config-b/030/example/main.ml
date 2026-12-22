open Configurator

let model = {|feature a;
feature b;
feature c;
constraint implication: a -> b;
constraint incompatibility: !(b && c);
default c = true;
|}

let item_text = function
  | Solver.Constraint label -> "constraint:" ^ label
  | Solver.Choice c ->
      Printf.sprintf "choice:%d(%s=%b)" c.id c.name c.value

let explanation items = String.concat ", " (List.map item_text items)

let provenance = function
  | Session.Explicit id -> Printf.sprintf "Explicit(choice:%d)" id
  | Session.Derived items -> "Derived[" ^ explanation items ^ "]"

let show_view (view : Session.view) =
  Printf.printf "Configurazioni compatibili: %d\n" view.compatible_count;
  List.iter (fun (name, classification) ->
    match classification with
    | Session.Free -> Printf.printf "  %s: libera\n" name
    | Session.Fixed (value, origin) ->
        Printf.printf "  %s=%b %s\n" name value (provenance origin))
    view.classifications;
  Printf.printf "Proposta: %s\n"
    (String.concat ", " (List.map (fun (name, value) ->
       Printf.sprintf "%s=%b" name value) view.proposal))

let show_response = function
  | Session.Updated v -> print_endline "Aggiornamento accettato"; show_view v
  | Session.Unchanged v -> print_endline "Nessun effetto"; show_view v
  | Session.Undone v -> print_endline "Undo riuscito"; show_view v
  | Session.Inspected v -> show_view v
  | Session.Exported values ->
      print_endline "Esportazione riuscita:";
      List.iter (fun (v : Session.exported_value) ->
        Printf.printf "  %s=%b %s\n" v.name v.value (provenance v.provenance)) values
  | Session.Rejected error ->
      match error with
      | Session.Incompatible { candidate; core } ->
          Printf.printf "Scelta %d respinta; nucleo: [%s]\n"
            candidate.id (explanation core)
      | Session.Unresolved names ->
          Printf.printf "Export respinto: libere [%s]\n" (String.concat ", " names)
      | Session.Unknown_feature name -> Printf.printf "Nome sconosciuto: %s\n" name
      | Session.No_explicit_choice name -> Printf.printf "Nessuna scelta: %s\n" name
      | Session.Empty_history -> print_endline "Storia vuota"

let () =
  match Session.create model with
  | Error (Session.Diagnostics diagnostics) ->
      List.iter (fun (d : Syntax.diagnostic) ->
        let location = match d.position with
          | None -> ""
          | Some p -> Printf.sprintf "%d:%d: " p.line p.column
        in
        Printf.eprintf "%s%s\n" location d.message) diagnostics;
      exit 1
  | Error (Session.Inconsistent core) ->
      Printf.eprintf "Modello incompatibile: %s\n" (explanation core);
      exit 1
  | Ok session ->
      let run caption command =
        Printf.printf "\n%s\n" caption;
        show_response (Session.apply session command)
      in
      run "Inspect" Session.Inspect;
      run "Export iniziale" Session.Export;
      run "Choose(a,true)" (Session.Choose ("a", true));
      run "Choose(c,true)" (Session.Choose ("c", true));
      run "Remove(a)" (Session.Remove "a");
      run "Undo" Session.Undo;
      run "Export" Session.Export

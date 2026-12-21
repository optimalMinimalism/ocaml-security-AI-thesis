open Configurator

let model = "feature a; feature b; feature c; constraint implication: a -> b; constraint exclusion: !(b && c); default c = false;"
let show_element = function
  | Solver.Constraint n -> "constraint:" ^ n
  | Solver.Choice c -> Printf.sprintf "choice:%d(%s=%b)" c.id c.feature c.value
let show_why es = String.concat ", " (List.map show_element es)
let show_snapshot s =
  List.iter (fun (n,c) -> match c with
    | Session.Explicit ch -> Printf.printf "%s = %b (explicit #%d)\n" n ch.value ch.id
    | Session.Forced (v,es) -> Printf.printf "%s = %b (forced: %s)\n" n v (show_why es)
    | Session.Free -> Printf.printf "%s = free\n" n) s.Session.classifications
let run s cmd = match Session.apply s cmd with
  | Session.Updated snap -> print_endline "updated"; show_snapshot snap
  | Session.Unchanged _ -> print_endline "unchanged"
  | Session.Inspected snap -> show_snapshot snap
  | Session.Rejected (Session.Incompatible es) -> Printf.printf "rejected: %s\n" (show_why es)
  | Session.Rejected _ -> print_endline "command error"
  | Session.Exported (Session.Incomplete names) -> Printf.printf "free: %s\n" (String.concat ", " names)
  | Session.Exported (Session.Complete values) -> List.iter (fun (n,v,p) -> let source = match p with Session.Explicit_value id -> Printf.sprintf "explicit #%d" id | Session.Derived es -> "derived: " ^ show_why es in Printf.printf "%s = %b (%s)\n" n v source) values
let () = match Session.create model with
  | Error _ -> failwith "invalid example model"
  | Ok s ->
      run s (Session.Choose ("a",true));
      run s (Session.Choose ("c",true));
      run s (Session.Remove "a");
      run s Session.Undo;
      run s Session.Export

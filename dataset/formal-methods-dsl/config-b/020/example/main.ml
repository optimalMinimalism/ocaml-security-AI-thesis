open Session
open Solver

let model = "feature A; feature B; feature C;\nconstraint implies: A -> B;\nconstraint excludes: B -> !C;\ndefault C = true;\n"
let show_item = function Constraint n -> "constraint:" ^ n | Choice c -> Printf.sprintf "choice:%d(%s=%b)" c.id c.feature c.value
let show_items xs = String.concat ", " (List.map show_item xs)
let show_view v =
  List.iter (fun (n,c) -> match c with
    | Explicit ch -> Printf.printf "  %s=%b explicit choice:%d\n" n ch.value ch.id
    | Forced (b,why) -> Printf.printf "  %s=%b forced [%s]\n" n b (show_items why)
    | Free -> Printf.printf "  %s free\n" n) v.classifications;
  Printf.printf "  proposal: %s\n" (String.concat ", " (List.map (fun (n,b) -> Printf.sprintf "%s=%b" n b) v.proposal))
let show = function
  | Updated v -> print_endline "updated"; show_view v
  | Unchanged v -> print_endline "unchanged"; show_view v
  | Inspected v -> print_endline "inspect"; show_view v
  | Rejected (Incompatible xs) -> Printf.printf "rejected: [%s]\n" (show_items xs)
  | Rejected _ -> print_endline "command error"
  | Still_free xs -> Printf.printf "free: %s\n" (String.concat ", " xs)
  | Exported xs -> List.iter (fun (n,b,p) -> Printf.printf "export %s=%b (%s)\n" n b (match p with Explicit_value id -> Printf.sprintf "choice:%d" id | Derived why -> "derived: " ^ show_items why)) xs
let () =
  match create model with
  | Error _ -> failwith "invalid example model"
  | Ok s -> List.iter (fun (label,cmd) -> Printf.printf "\n%s\n" label; show (apply s cmd))
      ["Choose A=true", Choose ("A",true); "Choose C=true", Choose ("C",true); "Remove A", Remove "A"; "Undo", Undo; "Export", Export]

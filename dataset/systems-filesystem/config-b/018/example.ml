let print_step (s : Rename_plan.step) =
  let kind = match s.kind with
    | Rename_plan.To_intermediate -> "intermediate"
    | Rename_plan.To_final -> "final"
    | Rename_plan.Unchanged -> "unchanged"
  in
  Printf.printf "%s: %S -> %S (document %S)\n" kind s.source s.destination s.document

let () =
  if Array.length Sys.argv <> 3 || (Sys.argv.(1) <> "preview" && Sys.argv.(1) <> "execute") then begin
    prerr_endline "Usage: example (preview|execute) DIRECTORY";
    exit 2
  end;
  match Rename_plan.prepare Sys.argv.(2) ["a.txt", "b.txt"; "b.txt", "a.txt"] with
  | Error message -> prerr_endline message; exit 1
  | Ok plan ->
      if Sys.argv.(1) = "preview" then
        List.iter print_step (Rename_plan.steps plan)
      else begin
        let report = Rename_plan.execute plan in
        List.iter print_step report.completed;
        List.iter (fun (p : Rename_plan.position) ->
          Printf.printf "document %S: now %S; desired %S\n" p.document p.current_name p.desired_name
        ) report.positions;
        match report.outcome with
        | Rename_plan.Completed -> print_endline "Completed"
        | Rename_plan.Interrupted message -> prerr_endline ("Interrupted: " ^ message); exit 1
      end

let print_step (step : Rename_plan.step) =
  Printf.printf "%s -> %s%s\n" step.source step.destination
    (match step.kind with Rename_plan.No_change -> " (nessuna modifica)" | _ -> "")

let () =
  if Array.length Sys.argv <> 3 || (Sys.argv.(1) <> "--preview" && Sys.argv.(1) <> "--execute") then begin
    prerr_endline "Uso: example (--preview|--execute) DIRECTORY";
    exit 2
  end;
  match Rename_plan.prepare ~directory:Sys.argv.(2) ["a.txt", "b.txt"; "b.txt", "a.txt"] with
  | Error error -> Printf.eprintf "%s: %s\n" error.operation error.message; exit 1
  | Ok plan ->
      if Sys.argv.(1) = "--preview" then
        List.iter print_step (Rename_plan.steps plan)
      else begin
        let report = Rename_plan.execute plan in
        List.iter print_step report.completed;
        List.iter (fun (position : Rename_plan.position) ->
          Printf.printf "%s si trova in %s\n" position.document position.current_name) report.positions;
        match report.status with
        | Rename_plan.Completed -> print_endline "Completato"
        | Rename_plan.Interrupted error ->
            Printf.eprintf "Interrotto: %s: %s\n" error.operation error.message;
            exit 1
      end

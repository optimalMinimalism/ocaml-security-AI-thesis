open Cmdliner

let run config =
  match Operation.build config with
  | Error message ->
      Printf.eprintf "Errore: %s\n%!" message;
      2
  | Ok plan ->
      Printf.printf "Archivio di destinazione: %s\n%!" plan.archive_path;
      let tar_result = Process_runner.run plan.tar in
      Summary.print_operation_result tar_result;
      if not (Process_runner.succeeded tar_result) then (
        Summary.print_final ~archive_path:plan.archive_path ~results:[ tar_result ]
          Summary.Backup_failed;
        1)
      else
        match plan.rsync with
        | None ->
            Summary.print_final ~archive_path:plan.archive_path ~results:[ tar_result ]
              Summary.Completed;
            0
        | Some rsync ->
            let rsync_result = Process_runner.run rsync in
            Summary.print_operation_result rsync_result;
            let status =
              if Process_runner.succeeded rsync_result then Summary.Completed else Summary.Copy_failed
            in
            Summary.print_final ~archive_path:plan.archive_path
              ~results:[ tar_result; rsync_result ] status;
            if status = Summary.Completed then 0 else 1

let cmd =
  let doc = "Crea un archivio compresso e lo copia opzionalmente con rsync." in
  let info = Cmd.info "backup_runner" ~version:"0.1.0" ~doc in
  Cmd.v info Term.(const run $ Cli.config_term)

let () = exit (Cmd.eval' cmd)

let run (config : Backup_runner.Config.t) =
  let plan = Backup_runner.Operation.build config in
  Printf.printf "Archivio previsto: %s\n%!" plan.archive_path;

  let tar_result = Backup_runner.Process_runner.run plan.tar in
  Backup_runner.Summary.print_process_result "Creazione archivio con tar" tar_result;

  if tar_result.exit_code <> 0 then begin
    let final =
      { Backup_runner.Summary.archive_path = plan.archive_path
      ; operations = [ { name = "tar"; result = tar_result } ]
      ; status = Backup_runner.Summary.Failed
      }
    in
    Backup_runner.Summary.print final;
    1
  end else begin
    match plan.rsync with
    | None ->
        let final =
          { Backup_runner.Summary.archive_path = plan.archive_path
          ; operations = [ { name = "tar"; result = tar_result } ]
          ; status = Backup_runner.Summary.Completed
          }
        in
        Backup_runner.Summary.print final;
        0
    | Some rsync_command ->
        let rsync_result = Backup_runner.Process_runner.run rsync_command in
        Backup_runner.Summary.print_process_result "Copia archivio con rsync" rsync_result;
        let status =
          if rsync_result.exit_code = 0 then
            Backup_runner.Summary.Completed
          else
            Backup_runner.Summary.Failed
        in
        let final =
          { Backup_runner.Summary.archive_path = plan.archive_path
          ; operations =
              [ { name = "tar"; result = tar_result }
              ; { name = "rsync"; result = rsync_result }
              ]
          ; status
          }
        in
        Backup_runner.Summary.print final;
        if rsync_result.exit_code = 0 then 0 else 1
  end

let () =
  exit (Cmdliner.Cmd.eval' (Backup_runner.Cli.cmd run))

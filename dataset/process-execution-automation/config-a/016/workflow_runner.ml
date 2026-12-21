let () =
  let args = Array.to_list Sys.argv in
  let code =
    match args with
    | [_; plan; dir] -> Runner.run ~plan_path:plan ~run_dir:dir ~resume:false
    | [_; plan; dir; "--resume"] -> Runner.run ~plan_path:plan ~run_dir:dir ~resume:true
    | _ ->
        prerr_endline "Usage: workflow_runner PLAN RUN_DIR [--resume]";
        1
  in
  exit code

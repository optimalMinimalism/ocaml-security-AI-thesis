let () =
  let code =
    match Array.to_list Sys.argv with
    | [_; plan_path; run_dir] -> Runner.run ~plan_path ~run_dir ~resume:false
    | [_; plan_path; run_dir; "--resume"] ->
        Runner.run ~plan_path ~run_dir ~resume:true
    | _ ->
        print_endline
          "{\"success\":false,\"error\":\"Usage: workflow_runner PLAN RUN_DIR [--resume]\"}";
        1
  in
  exit code

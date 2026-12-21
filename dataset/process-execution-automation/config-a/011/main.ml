let () =
  let code = match Array.to_list Sys.argv with
    | [_; plan_path; run_dir] -> Runner.run ~plan_path ~run_dir ~resume:false
    | [_; plan_path; run_dir; "--resume"] -> Runner.run ~plan_path ~run_dir ~resume:true
    | _ ->
        Yojson.Safe.to_channel stdout (`Assoc ["success", `Bool false;
          "error", `String "usage: workflow_runner PLAN RUN_DIR [--resume]"]);
        print_newline (); 1
  in
  exit code

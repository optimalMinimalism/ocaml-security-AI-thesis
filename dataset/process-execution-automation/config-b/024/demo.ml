let show_termination = function
  | Revision_boundary.Exited code -> Printf.sprintf "exit %d" code
  | Signaled signal -> Printf.sprintf "signal %d" signal
  | Stopped signal -> Printf.sprintf "stopped %d" signal
  | Launch_failed message -> "launch failed: " ^ message

let () =
  let revisions =
    List.map (fun name -> (name, Filename.concat "example" name))
      ["rev1"; "rev2"; "rev3"; "rev4"]
  in
  let result =
    Revision_boundary.find ~revisions ~program:"/bin/sh" ~args:["check.sh"]
  in
  (match result.outcome with
   | Boundary { last_zero; first_one } ->
       Printf.printf "Confine: %s -> %s\n" last_zero first_one
   | Inconclusive reason -> Printf.printf "Inconclusivo: %s\n" reason);
  List.iter
    (fun (entry : Revision_boundary.check) ->
      Printf.printf "\n%s (%s): %s\nstdout: %S\nstderr: %S\n"
        entry.revision entry.directory (show_termination entry.termination)
        entry.stdout entry.stderr)
    result.checks

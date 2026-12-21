let () =
  if Array.length Sys.argv <> 2 then begin
    prerr_endline "Usage: dune exec ./demo.exe -- /absolute/path/to/verify.sh";
    exit 2
  end;
  let root = Sys.getcwd () in
  let revisions = List.map (fun name -> name, Filename.concat root ("example/" ^ name))
    ["rev1"; "rev2"; "rev3"; "rev4"] in
  let result = Revision_boundary.find ~revisions ~program:Sys.argv.(1) ~args:[] in
  List.iter (fun (check : Revision_boundary.check) ->
    let status = match check.termination with
      | Exited n -> Printf.sprintf "exited %d" n
      | Signaled n -> Printf.sprintf "signal %d" n
      | Stopped n -> Printf.sprintf "stopped %d" n
      | Start_error s -> "start error: " ^ s
    in
    Printf.printf "%s: %s\nstdout: %S\nstderr: %S\n"
      check.revision status check.stdout check.stderr
  ) result.checks;
  match result.outcome with
  | Boundary { last_zero; first_one } ->
      Printf.printf "Boundary: %s -> %s\n" last_zero first_one
  | Inconclusive reason -> Printf.printf "Inconclusive: %s\n" reason

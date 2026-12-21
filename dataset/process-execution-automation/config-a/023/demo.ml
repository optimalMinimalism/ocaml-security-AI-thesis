let status_string = function
  | Unix.WEXITED code -> Printf.sprintf "exited %d" code
  | Unix.WSIGNALED signal -> Printf.sprintf "signaled %d" signal
  | Unix.WSTOPPED signal -> Printf.sprintf "stopped %d" signal

let () =
  if Array.length Sys.argv <> 4 then (
    prerr_endline "Usage: dune exec ./demo.exe -- WORKDIR TAR DESTINATION";
    exit 2
  );
  let report = Delivery_archive.create
    ~cwd:Sys.argv.(1) ~files:["one.txt"; "two.txt"]
    ~tar:Sys.argv.(2) ~destination:Sys.argv.(3) in
  Printf.printf "Index: %s\n%s\nStatus: %s\nstdout:\n%s\nstderr:\n%s\n"
    report.index_path (Yojson.Safe.pretty_to_string report.index)
    (status_string report.status) report.stdout report.stderr;
  (match report.archive_path, report.partial_path with
   | Some path, _ -> Printf.printf "Archive: %s\n" path
   | _, Some path -> Printf.printf "Partial archive: %s\n" path
   | _ -> Printf.printf "No archive produced\n");
  match report.status with Unix.WEXITED 0 -> () | _ -> exit 1

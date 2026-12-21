let string_of_status = function
  | Unix.WEXITED n -> Printf.sprintf "exit %d" n
  | Unix.WSIGNALED n -> Printf.sprintf "signal %d" n
  | Unix.WSTOPPED n -> Printf.sprintf "stopped %d" n

let () =
  if Array.length Sys.argv <> 4 then (
    Printf.eprintf "Usage: %s WORKDIR TAR DESTINATION\n" Sys.argv.(0);
    exit 2
  );
  let report =
    Delivery_archive.create ~cwd:Sys.argv.(1) ~files:["first.txt"; "second.txt"]
      ~tar:Sys.argv.(2) ~destination:Sys.argv.(3)
  in
  Printf.printf "Index: %s\nJSON: %s\nStatus: %s\nPublished: %b\nArchive: %s\nstdout:\n%s\nstderr:\n%s\n"
    report.index_path (Yojson.Safe.to_string report.index_json)
    (string_of_status report.status) report.published report.archive_path
    report.stdout report.stderr;
  if not report.published then exit 1

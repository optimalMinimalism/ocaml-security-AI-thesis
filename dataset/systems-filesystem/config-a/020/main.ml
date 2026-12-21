open Text_archive
let usage () = failwith "usage: main init DOCUMENTS ARCHIVE | main COMMAND ARCHIVE [arguments]; commands: begin-update, step LIMIT, status, retry, publish, cancel, search all|any WORD..."
let stats_json (s : statistics) = `Assoc ["id", (match s.id with None -> `Null | Some x -> `String x); "phase", `String (match s.phase with Idle -> "idle" | Preparing -> "preparing" | Ready -> "ready"); "expected", `Int s.expected; "completed", `Int s.completed; "pending", `Int s.pending; "errors", `List (List.map (fun (path, message) -> `Assoc ["path", `String path; "message", `String message]) s.errors)]
let result_json (r : Text_archive.result) = `Assoc ["path", `String r.path; "line", `Int r.line; "counts", `Assoc (List.map (fun (w, n) -> w, `Int n) r.counts)]
let unwrap encode = function Ok x -> encode x | Error e -> failwith e
let unit_json () = `Assoc ["ok", `Bool true]
let run = function
  | [_; "init"; documents; archive] -> unwrap unit_json (init ~documents ~archive)
  | [_; "begin-update"; archive] -> unwrap stats_json (begin_update ~archive)
  | [_; "step"; archive; limit] -> unwrap stats_json (step ~archive ~limit:(int_of_string limit))
  | [_; "status"; archive] -> unwrap stats_json (status ~archive)
  | [_; "retry"; archive] -> unwrap stats_json (retry ~archive)
  | [_; "publish"; archive] -> unwrap unit_json (publish ~archive)
  | [_; "cancel"; archive] -> unwrap unit_json (cancel ~archive)
  | _ :: "search" :: archive :: mode :: words -> let mode = match mode with "all" -> All | "any" -> Any | _ -> usage () in unwrap (fun rs -> `List (List.map result_json rs)) (search ~archive ~mode ~words)
  | _ -> usage ()
let () = try let json = run (Array.to_list Sys.argv) in print_endline (Yojson.Basic.to_string json) with e -> prerr_endline (Yojson.Basic.to_string (`Assoc ["error", `String (Printexc.to_string e)])); exit 1

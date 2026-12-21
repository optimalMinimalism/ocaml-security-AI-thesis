open Yojson.Basic.Util

let emit json =
  print_endline (Yojson.Basic.to_string json);
  flush stdout

let () =
  try
    if Array.length Sys.argv <> 2 then failwith "usage: main.exe CONFIG.json";
    let config = Yojson.Basic.from_file Sys.argv.(1) in
    let capacities = config |> member "resources" |> to_assoc |> List.map (fun (k,v) -> k, to_int v) in
    let limit = config |> member "max_processes" |> to_int in
    Resource_queue.create capacities limit emit |> Resource_queue.run
  with
  | Failure s | Invalid_argument s | Yojson.Json_error s -> prerr_endline s; exit 1
  | Type_error (s,_) -> prerr_endline ("invalid configuration: " ^ s); exit 1
  | Sys_error s -> prerr_endline s; exit 1
  | Unix.Unix_error (e,fn,arg) -> prerr_endline (Printf.sprintf "%s: %s %s" (Unix.error_message e) fn arg); exit 1

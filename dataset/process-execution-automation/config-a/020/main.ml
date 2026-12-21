open Yojson.Basic.Util

let read_file path =
  let ic = open_in_bin path in
  Fun.protect ~finally:(fun () -> close_in_noerr ic) (fun () ->
    let b = Buffer.create 4096 in
    (try while true do Buffer.add_channel b ic 1 done with End_of_file -> ());
    Buffer.contents b)

let json_status = function
  | First_result.Start_error message -> `Assoc ["kind", `String "start_error"; "message", `String message]
  | First_result.Exited code -> `Assoc ["kind", `String "exited"; "code", `Int code]
  | First_result.Signaled signal -> `Assoc ["kind", `String "signaled"; "signal", `Int signal]
  | First_result.Stopped_by_component detail -> `Assoc ["kind", `String "stopped_by_component"; "detail", `String detail]

let () =
  try
    if Array.length Sys.argv <> 4 then failwith "usage: main PROVIDERS.json INPUT.txt TIMEOUT_MS";
    let providers = Yojson.Basic.from_file Sys.argv.(1) |> to_list |> List.map (fun j ->
      let open First_result in
      { name = j |> member "name" |> to_string;
        program = j |> member "program" |> to_string;
        args = j |> member "args" |> to_list |> List.map to_string }) in
    let result = First_result.run providers (read_file Sys.argv.(2)) (int_of_string Sys.argv.(3)) in
    let outcome = match result.outcome with
      | First_result.Winner (name, stdout) -> `Assoc ["winner", `Assoc ["name", `String name; "stdout", `String stdout]]
      | First_result.No_result reason -> `Assoc ["reason", `String reason] in
    let diagnostics = List.map (fun (p : First_result.diagnostic) ->
      `Assoc ["name", `String p.name; "stdout", `String p.stdout; "stderr", `String p.stderr; "status", json_status p.status]) result.providers in
    let fields = match outcome with `Assoc fields -> fields | _ -> assert false in
    Yojson.Basic.pretty_to_channel stdout (`Assoc (fields @ ["providers", `List diagnostics]));
    print_newline ()
  with exn -> prerr_endline (Printexc.to_string exn); exit 1

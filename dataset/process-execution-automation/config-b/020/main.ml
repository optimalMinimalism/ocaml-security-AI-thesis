open Yojson.Basic.Util

let read_file path =
  let ch = open_in_bin path in
  Fun.protect ~finally:(fun () -> close_in_noerr ch) (fun () ->
    let b = Buffer.create 4096 in
    let bytes = Bytes.create 4096 in
    let rec loop () = match input ch bytes 0 (Bytes.length bytes) with
      | 0 -> Buffer.contents b
      | n -> Buffer.add_subbytes b bytes 0 n; loop ()
    in loop ())

let () =
  try
    if Array.length Sys.argv <> 4 then failwith "usage: main PROVIDERS.json INPUT.txt TIMEOUT_MS";
    let providers = Yojson.Basic.from_file Sys.argv.(1) |> to_list |> List.map (fun json ->
      let name = json |> member "name" |> to_string in
      let program = json |> member "program" |> to_string in
      let args = json |> member "args" |> to_list |> List.map to_string in
      First_result.{ name; program; args }) in
    let input = read_file Sys.argv.(2) in
    let timeout_ms = int_of_string Sys.argv.(3) in
    let result = First_result.run ~providers ~input ~timeout_ms in
    Yojson.Basic.pretty_to_channel stdout (First_result.to_yojson result);
    output_char stdout '\n'
  with e ->
    prerr_endline (Printexc.to_string e);
    exit 2

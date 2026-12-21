open Yojson.Basic.Util

let rec loop () =
  match input_line stdin with
  | line ->
      let request = Yojson.Basic.from_string line in
      let id = request |> member "id" |> to_int in
      let text = request |> member "text" |> to_string in
      let response = `Assoc [
        ("id", `Int id);
        ("result", `String (String.uppercase_ascii text))
      ] in
      print_endline (Yojson.Basic.to_string response);
      flush stdout;
      loop ()
  | exception End_of_file -> ()

let () =
  try loop () with exn ->
    prerr_endline ("demo_worker: " ^ Printexc.to_string exn);
    exit 1

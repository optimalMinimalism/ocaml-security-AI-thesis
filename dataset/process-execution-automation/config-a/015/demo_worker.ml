open Yojson.Basic.Util

let () =
  try
    while true do
      let line = input_line stdin in
      let request = Yojson.Basic.from_string line in
      let id = request |> member "id" |> to_int in
      let text = request |> member "text" |> to_string in
      let response = `Assoc [ ("id", `Int id); ("result", `String (String.uppercase_ascii text)) ] in
      Yojson.Basic.to_channel stdout response;
      output_char stdout '\n';
      flush stdout
    done
  with End_of_file -> ()

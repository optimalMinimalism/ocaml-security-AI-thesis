let emit json =
  output_string stdout (Yojson.Safe.to_string json);
  output_char stdout '\n';
  flush stdout

let run () =
  let rec loop () =
    match input_line stdin with
    | line ->
        let fields =
          match Yojson.Safe.from_string line with
          | `Assoc fields -> fields
          | _ -> failwith "La richiesta deve essere un oggetto"
        in
        let id =
          match List.assoc_opt "id" fields with
          | Some (`Int id) -> id
          | _ -> failwith "id intero mancante"
        in
        let text =
          match List.assoc_opt "text" fields with
          | Some (`String text) -> text
          | _ -> failwith "text stringa mancante"
        in
        emit (`Assoc ["id", `Int id;
                      "result", `String (String.uppercase_ascii text)]);
        loop ()
    | exception End_of_file -> ()
  in
  loop ()

let () =
  try run () with exn ->
    prerr_endline (Printexc.to_string exn);
    exit 1

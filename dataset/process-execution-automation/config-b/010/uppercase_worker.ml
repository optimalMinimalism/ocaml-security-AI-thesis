let handle line =
  let fields =
    match Yojson.Safe.from_string line with
    | `Assoc fields -> fields
    | _ -> failwith "Richiesta non oggetto"
  in
  let id =
    match List.assoc_opt "id" fields with
    | Some (`Int id) -> id
    | _ -> failwith "id mancante o non intero"
  in
  let text =
    match List.assoc_opt "text" fields with
    | Some (`String text) -> text
    | _ -> failwith "text mancante o non stringa"
  in
  id, text

let () =
  let dictionary = Hashtbl.create 128 in
  let rec loop () =
    match input_line stdin with
    | exception End_of_file -> ()
    | line ->
        let id, text = handle line in
        let result =
          match Hashtbl.find_opt dictionary text with
          | Some result -> result
          | None ->
              let result = String.uppercase_ascii text in
              Hashtbl.add dictionary text result;
              result
        in
        Printf.eprintf "Elaborata richiesta %d\n%!" id;
        Yojson.Safe.to_channel stdout
          (`Assoc ["id", `Int id; "result", `String result]);
        output_char stdout '\n';
        flush stdout;
        loop ()
  in
  try loop () with exn ->
    Printf.eprintf "Errore: %s\n%!" (Printexc.to_string exn);
    exit 1

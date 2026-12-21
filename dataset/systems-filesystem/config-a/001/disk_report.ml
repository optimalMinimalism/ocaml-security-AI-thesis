let parse_k text =
  let length = String.length text in
  let rec digits index =
    index = length ||
    (text.[index] >= '0' && text.[index] <= '9' && digits (index + 1))
  in
  if length = 0 || not (digits 0) then None
  else
    match int_of_string_opt text with
    | Some value when value >= 0 -> Some value
    | _ -> None

let main () =
  let usage () =
    prerr_endline "Uso: disk_report DIRECTORY K [NOME_DIRECTORY_ESCLUSA ...]";
    prerr_endline "K deve essere un intero decimale non negativo rappresentabile come int OCaml.";
    2
  in
  match Array.to_list Sys.argv with
  | _program :: root :: k_text :: excluded_names ->
      (match parse_k k_text with
       | None -> usage ()
       | Some k ->
           let report = Analysis.analyze ~root ~k ~excluded_names in
           Yojson.Safe.to_channel stdout (Analysis.to_yojson report);
           output_char stdout '\n';
           flush stdout;
           0)
  | _ -> usage ()

let () = exit (main ())

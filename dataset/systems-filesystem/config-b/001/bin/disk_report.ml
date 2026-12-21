let usage message =
  Printf.eprintf "%s\nUso: disk_report RADICE K [NOME_DIRECTORY_ESCLUSA ...]\n%!" message;
  exit 2

let main () =
  match Array.to_list Sys.argv with
  | _program :: root :: k_text :: excluded_names ->
      let k =
        match int_of_string_opt k_text with
        | Some n when n >= 0 -> n
        | _ -> usage "K deve essere un intero non negativo rappresentabile come int OCaml."
      in
      let report = Disk_analysis.analyze ~root ~k ~excluded_names in
      Yojson.Safe.to_channel stdout (Disk_analysis.to_yojson report);
      output_char stdout '\n';
      flush stdout
  | _ -> usage "Argomenti insufficienti."

let () = main ()

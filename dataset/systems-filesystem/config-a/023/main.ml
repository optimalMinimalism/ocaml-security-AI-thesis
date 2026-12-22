let usage () =
  Printf.eprintf
    "Uso: %s (preview|execute) INGRESSO INDICE DESTINAZIONE...\n"
    Sys.argv.(0);
  exit 2

let print_assignment (item : Distributor.assignment) =
  Printf.printf "%S -> %S [destinazione=%d]"
    item.source item.destination item.destination_index

let outcome_text = function
  | Distributor.Moved -> "spostato"
  | Distributor.Conflict -> "conflitto"
  | Distributor.Error error ->
      Printf.sprintf "errore: %s(%S): %s"
        error.operation error.argument (Unix.error_message error.code)

let run () =
  match Array.to_list Sys.argv with
  | _ :: mode :: input_dir :: index_text :: destinations
    when destinations <> [] && (mode = "preview" || mode = "execute") ->
      let start_index =
        match int_of_string_opt index_text with
        | Some index -> index
        | None -> invalid_arg "L'indice deve essere un numero intero"
      in
      if mode = "preview" then (
        let plan =
          Distributor.preview ~input_dir ~destinations ~start_index
        in
        List.iter
          (fun item -> print_assignment item; print_newline ())
          plan)
      else (
        let report =
          Distributor.execute ~input_dir ~destinations ~start_index
        in
        List.iter
          (fun (result : Distributor.file_result) ->
            print_assignment result.assignment;
            Printf.printf " : %s; prossimo indice=%d\n"
              (outcome_text result.outcome) result.next_index)
          report.results;
        Printf.printf "Indice di ripresa: %d\n" report.next_index;
        if List.exists
             (fun (result : Distributor.file_result) ->
               match result.outcome with
               | Distributor.Moved -> false
               | Distributor.Conflict | Distributor.Error _ -> true)
             report.results
        then exit 1)
  | _ -> usage ()

let () =
  try run () with
  | Invalid_argument message | Sys_error message ->
      Printf.eprintf "%s\n" message;
      exit 2
  | Unix.Unix_error (code, operation, argument) ->
      Printf.eprintf "%s(%S): %s\n"
        operation argument (Unix.error_message code);
      exit 2

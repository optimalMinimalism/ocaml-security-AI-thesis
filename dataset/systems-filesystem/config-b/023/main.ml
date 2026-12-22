let usage () =
  prerr_endline
    "Uso: distributor (preview|execute) INGRESSO INDICE DESTINAZIONE [DESTINAZIONE ...]";
  exit 2

let fail message =
  prerr_endline ("Errore: " ^ message);
  exit 1

let print_assignment (item : Distributor.assignment) =
  Printf.printf "%S -> %S" item.source item.destination

let () =
  match Array.to_list Sys.argv with
  | _ :: mode :: input :: index :: destinations when destinations <> [] ->
      let start_index =
        match int_of_string_opt index with
        | Some index -> index
        | None -> usage ()
      in
      (match mode with
       | "preview" ->
           (match Distributor.preview ~input ~destinations ~start_index with
            | Error message -> fail message
            | Ok plan ->
                List.iter
                  (fun item -> print_assignment item; print_newline ()) plan)
       | "execute" ->
           (match Distributor.execute ~input ~destinations ~start_index with
            | Error message -> fail message
            | Ok execution ->
                let failed = ref false in
                List.iter
                  (fun (outcome : Distributor.file_result) ->
                    print_assignment outcome.assignment;
                    let label =
                      match outcome.status with
                      | Distributor.Moved -> "spostato"
                      | Distributor.Conflict ->
                          failed := true;
                          "conflitto"
                      | Distributor.Error message ->
                          failed := true;
                          "errore: " ^ message
                    in
                    Printf.printf " : %s; prossimo indice=%d\n"
                      label outcome.next_index)
                  execution.outcomes;
                Printf.printf "Indice di ripresa: %d\n" execution.next_index;
                if !failed then exit 1)
       | _ -> usage ())
  | _ -> usage ()

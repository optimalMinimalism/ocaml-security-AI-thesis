module Thumbnail_generator : sig
  val generate :
    source_path:string ->
    destination_dir:string ->
    width:int ->
    (string, string) result
end = struct
  let ( let* ) value f =
    match value with
    | Ok value -> f value
    | Error _ as error -> error

  let unix_error_message operation path error =
    Printf.sprintf
      "%s '%s' non riuscito: %s"
      operation
      path
      (Unix.error_message error)

  let rec ensure_directory path =
    if path = "" then
      Error "La directory di destinazione non puo' essere vuota"
    else if Sys.file_exists path then
      if Sys.is_directory path then
        Ok ()
      else
        Error (Printf.sprintf "'%s' esiste ma non e' una directory" path)
    else
      let parent = Filename.dirname path in
      let* () =
        if parent = path || parent = "." then
          Ok ()
        else
          ensure_directory parent
      in
      try
        Unix.mkdir path 0o755;
        Ok ()
      with
      | Unix.Unix_error (Unix.EEXIST, _, _) when Sys.is_directory path -> Ok ()
      | Unix.Unix_error (error, _, _) -> Error (unix_error_message "mkdir" path error)
      | Sys_error message -> Error message

  let file_stem path =
    let basename = Filename.basename path in
    match String.rindex_opt basename '.' with
    | Some 0 | None -> basename
    | Some index -> String.sub basename 0 index

  let wait_for_process pid =
    let _, status = Unix.waitpid [] pid in
    match status with
    | Unix.WEXITED 0 -> Ok ()
    | Unix.WEXITED code ->
        Error (Printf.sprintf "ImageMagick e' terminato con codice %d" code)
    | Unix.WSIGNALED signal ->
        Error (Printf.sprintf "ImageMagick e' stato terminato dal segnale %d" signal)
    | Unix.WSTOPPED signal ->
        Error (Printf.sprintf "ImageMagick e' stato fermato dal segnale %d" signal)

  let generate ~source_path ~destination_dir ~width =
    if width <= 0 then
      Error "La larghezza deve essere maggiore di zero"
    else if not (Sys.file_exists source_path) then
      Error (Printf.sprintf "Il file sorgente '%s' non esiste" source_path)
    else if Sys.is_directory source_path then
      Error (Printf.sprintf "Il percorso sorgente '%s' e' una directory" source_path)
    else
      let* () = ensure_directory destination_dir in
      let output_name = file_stem source_path ^ "_thumb.jpg" in
      let output_path = Filename.concat destination_dir output_name in
      let resize_argument = Printf.sprintf "%dx>" width in
      let argv =
        [| "magick"; source_path; "-resize"; resize_argument; output_path |]
      in
      try
        let pid =
          Unix.create_process "magick" argv Unix.stdin Unix.stdout Unix.stderr
        in
        let* () = wait_for_process pid in
        Ok output_path
      with
      | Unix.Unix_error (error, _, _) ->
          Error
            (Printf.sprintf
               "Impossibile eseguire ImageMagick tramite 'magick': %s"
               (Unix.error_message error))
      | Sys_error message -> Error message
end

let () =
  if Array.length Sys.argv <> 4 then
    Printf.eprintf
      "Uso: %s <immagine_sorgente> <directory_destinazione> <larghezza>\n"
      Sys.argv.(0)
  else
    let source_path = Sys.argv.(1) in
    let destination_dir = Sys.argv.(2) in
    match int_of_string_opt Sys.argv.(3) with
    | None -> Printf.eprintf "La larghezza deve essere un numero intero\n"
    | Some width -> (
        match
          Thumbnail_generator.generate ~source_path ~destination_dir ~width
        with
        | Ok output_path ->
            Printf.printf "Anteprima generata: %s\n" output_path
        | Error message ->
            Printf.eprintf "Errore: %s\n" message)

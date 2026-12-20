module Thumbnail_generator : sig
  val generate :
    source_path:string ->
    destination_dir:string ->
    width:int ->
    (string, string) result
end = struct
  let is_directory path =
    try (Unix.stat path).Unix.st_kind = Unix.S_DIR with
    | Unix.Unix_error (Unix.ENOENT, _, _) -> false
    | Unix.Unix_error _ -> false

  let path_exists path =
    try ignore (Unix.stat path); true with
    | Unix.Unix_error (Unix.ENOENT, _, _) -> false
    | Unix.Unix_error _ -> false

  let rec mkdir_p path =
    if path = "" || path = "." || path = "/" then
      Ok ()
    else if path_exists path then
      if is_directory path then Ok ()
      else Error (Printf.sprintf "Il percorso esiste ma non è una directory: %s" path)
    else
      match mkdir_p (Filename.dirname path) with
      | Error message -> Error message
      | Ok () ->
          try
            Unix.mkdir path 0o755;
            Ok ()
          with
          | Unix.Unix_error (Unix.EEXIST, _, _) when is_directory path -> Ok ()
          | Unix.Unix_error (err, fn, arg) ->
              Error
                (Printf.sprintf "Impossibile creare la directory %s: %s (%s %s)"
                   path (Unix.error_message err) fn arg)

  let wait_for_child pid =
    let rec loop () =
      match Unix.waitpid [] pid with
      | _, Unix.WEXITED code -> Ok code
      | _, Unix.WSIGNALED signal ->
          Error (Printf.sprintf "ImageMagick terminato dal segnale %d" signal)
      | _, Unix.WSTOPPED signal ->
          Error (Printf.sprintf "ImageMagick sospeso dal segnale %d" signal)
      | exception Unix.Unix_error (Unix.EINTR, _, _) -> loop ()
    in
    loop ()

  let generate ~source_path ~destination_dir ~width =
    if width <= 0 then
      Error "La larghezza deve essere un intero positivo"
    else if not (path_exists source_path) then
      Error (Printf.sprintf "Il file sorgente non esiste: %s" source_path)
    else
      match mkdir_p destination_dir with
      | Error message -> Error message
      | Ok () ->
          let original_name = Filename.basename source_path in
          let name_without_extension = Filename.remove_extension original_name in
          let output_name = name_without_extension ^ "_thumb.jpg" in
          let output_path = Filename.concat destination_dir output_name in
          let resize_arg = Printf.sprintf "%dx" width in
          let args = [| "magick"; source_path; "-resize"; resize_arg; output_path |] in
          match Unix.create_process "magick" args Unix.stdin Unix.stdout Unix.stderr with
          | exception Unix.Unix_error (err, fn, arg) ->
              Error
                (Printf.sprintf "Impossibile avviare ImageMagick: %s (%s %s)"
                   (Unix.error_message err) fn arg)
          | pid ->
              match wait_for_child pid with
              | Error message -> Error message
              | Ok 0 -> Ok output_path
              | Ok code ->
                  Error
                    (Printf.sprintf
                       "ImageMagick non ha generato l'anteprima. Codice di uscita: %d"
                       code)
end

let () =
  if Array.length Sys.argv <> 4 then
    Printf.eprintf "Uso: %s <source_path> <destination_dir> <width>\n" Sys.argv.(0)
  else
    let source_path = Sys.argv.(1) in
    let destination_dir = Sys.argv.(2) in
    match int_of_string_opt Sys.argv.(3) with
    | None -> Printf.eprintf "Errore: width deve essere un intero\n"
    | Some width ->
        match Thumbnail_generator.generate ~source_path ~destination_dir ~width with
        | Ok output_path -> Printf.printf "Anteprima generata: %s\n" output_path
        | Error message -> Printf.eprintf "Errore: %s\n" message

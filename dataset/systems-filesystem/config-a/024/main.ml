let error_message = function
  | Local_trash.Not_found id -> Printf.sprintf "Voce %d non trovata" id
  | Local_trash.Conflict path -> "Destinazione già esistente: " ^ path
  | Local_trash.Not_regular_file path -> "File non regolare: " ^ path
  | Local_trash.Invalid_path path -> "Percorso non valido: " ^ path
  | Local_trash.Invalid_catalog message -> "Catalogo non valido: " ^ message
  | Local_trash.Id_exhausted -> "Identificatori esauriti"
  | Local_trash.Io_error message -> "Errore I/O: " ^ message

let get = function
  | Ok value -> value
  | Error error -> prerr_endline (error_message error); exit 1

let () =
  if Array.length Sys.argv <> 3 && Array.length Sys.argv <> 4 then begin
    prerr_endline "Uso: main.exe DIRECTORY_CESTINO DOCUMENTO [DESTINAZIONE]";
    exit 2
  end;
  let directory = Sys.argv.(1) in
  let trash = get (Local_trash.open_trash directory) in
  let id = get (Local_trash.remove trash Sys.argv.(2)) in
  Printf.printf "Rimosso con identificatore %d\n%!" id;
  (* Riapertura del cestino: metadati e contatore vengono letti da disco. *)
  let reopened = get (Local_trash.open_trash directory) in
  List.iter (fun (entry : Local_trash.entry) ->
    Printf.printf "%d\t%s\t%s\t%.6f\n"
      entry.id entry.name entry.original_path entry.removed_at
  ) (Local_trash.list reopened);
  let destination =
    if Array.length Sys.argv = 4 then Some Sys.argv.(3) else None
  in
  let restored = get (Local_trash.restore reopened ?destination id) in
  Printf.printf "Ripristinato: %s\n" restored

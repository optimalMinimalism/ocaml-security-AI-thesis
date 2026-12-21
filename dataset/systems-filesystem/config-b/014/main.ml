let get = function
  | Ok value -> value
  | Error error -> failwith (Local_trash.string_of_error error)

let () =
  if Array.length Sys.argv <> 3 then begin
    prerr_endline "Uso: dune exec ./main.exe -- DIRECTORY_CESTINO DOCUMENTO";
    exit 2
  end;
  try
    let directory = Sys.argv.(1) in
    let document = Sys.argv.(2) in
    let trash = get (Local_trash.open_trash directory) in
    let id = get (Local_trash.remove trash document) in
    Printf.printf "Documento rimosso; identificatore: %d\n%!" id;
    let reopened = get (Local_trash.open_trash directory) in
    List.iter (fun (entry : Local_trash.entry) ->
      Printf.printf "%d: %s (%s), rimosso %s\n%!"
        entry.id entry.name entry.original_path entry.removed_at
    ) (get (Local_trash.list reopened));
    let path = get (Local_trash.restore reopened id) in
    Printf.printf "Documento ripristinato: %s\n%!" path
  with Failure message ->
    prerr_endline message;
    exit 1

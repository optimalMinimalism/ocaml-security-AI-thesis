let unwrap = function
  | Ok value -> value
  | Error error ->
      prerr_endline (Local_trash.string_of_error error);
      exit 1

let () =
  if Array.length Sys.argv <> 3 then begin
    prerr_endline "Uso: main.exe DIRECTORY_CESTINO DOCUMENTO";
    exit 2
  end;
  let directory = Sys.argv.(1) in
  let trash = unwrap (Local_trash.open_trash directory) in
  let id = unwrap (Local_trash.remove trash Sys.argv.(2)) in
  Printf.printf "Rimosso con identificatore %d\n%!" id;
  (* The old handle is no longer used after reopening. *)
  let trash = unwrap (Local_trash.open_trash directory) in
  List.iter
    (fun (entry : Local_trash.entry) ->
      Printf.printf "%d | %s | %s | %.6f\n"
        entry.id entry.name entry.original_path entry.removed_at)
    (Local_trash.list trash);
  let destination = unwrap (Local_trash.restore trash id) in
  Printf.printf "Ripristinato: %s\n" destination

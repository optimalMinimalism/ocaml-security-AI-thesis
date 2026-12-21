open Local_trash

let describe = function
  | Not_found id -> Printf.sprintf "Elemento %d non trovato" id
  | Conflict path -> "Destinazione già esistente: " ^ path
  | Invalid_input message | Io_error message | Catalog_error message -> message

let get = function Ok x -> x | Error e -> failwith (describe e)

let () =
  if Array.length Sys.argv <> 3 then begin
    Printf.eprintf "Uso: %s DIRECTORY_CESTINO DOCUMENTO\n" Sys.argv.(0);
    exit 2
  end;
  try
    let trash = get (open_trash Sys.argv.(1)) in
    let id = get (remove trash Sys.argv.(2)) in
    Printf.printf "Rimosso: %d\n%!" id;
    let reopened = get (open_trash Sys.argv.(1)) in
    List.iter (fun e -> Printf.printf "%d: %s\n" e.id e.original_path) (get (list reopened));
    let path = get (restore reopened id) in
    Printf.printf "Ripristinato: %s\n" path
  with Failure message -> prerr_endline message; exit 1

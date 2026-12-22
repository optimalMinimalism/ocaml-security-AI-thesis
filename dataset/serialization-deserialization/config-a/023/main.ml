let unwrap = function
  | Ok value -> value
  | Error message ->
      prerr_endline ("Errore: " ^ message);
      exit 1

let () =
  let original : Indexed_image.image = {
    width = 4;
    height = 2;
    palette = [| (0, 0, 0); (255, 80, 20); (255, 255, 255) |];
    pixels = [| [| 0; 0; 1; 1 |]; [| 2; 1; 1; 0 |] |];
  } in
  let binary = unwrap (Indexed_image.encode original) in
  let restored = unwrap (Indexed_image.decode binary) in
  (* L'uguaglianza strutturale confronta anche il contenuto degli array. *)
  if original <> restored then begin
    prerr_endline "Errore: i dati ricostruiti differiscono dall'originale";
    exit 1
  end;
  Printf.printf "Round trip riuscito: %dx%d, %d colori, %d byte.\n"
    restored.width restored.height
    (Array.length restored.palette) (String.length binary)

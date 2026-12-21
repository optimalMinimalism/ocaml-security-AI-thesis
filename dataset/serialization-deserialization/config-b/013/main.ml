let unwrap = function
  | Ok value -> value
  | Error message -> failwith message

let () =
  let image : Indexed_image.image = {
    width = 4;
    height = 2;
    palette = [| (0, 0, 0); (255, 255, 255) |];
    pixels = [| [| 0; 0; 1; 1 |]; [| 1; 0; 0; 1 |] |];
  } in
  let encoded = unwrap (Indexed_image.encode image) in
  let decoded = unwrap (Indexed_image.decode encoded) in
  if decoded <> image then failwith "L'immagine ricostruita non coincide";
  Printf.printf "Round trip riuscito: %d byte\n" (String.length encoded)

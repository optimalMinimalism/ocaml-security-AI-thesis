let unwrap = function
  | Ok value -> value
  | Error message -> failwith message

let () =
  let original : Indexed_image.image = {
    width = 4;
    height = 2;
    palette = [| (0, 0, 0); (255, 255, 255) |];
    pixels = [| [| 0; 0; 1; 1 |]; [| 1; 0; 0; 1 |] |];
  } in
  let encoded = unwrap (Indexed_image.encode original) in
  let decoded = unwrap (Indexed_image.decode encoded) in
  if decoded <> original then failwith "Le immagini non coincidono";
  Printf.printf "Immagine ricostruita correttamente (%d byte).\n" (String.length encoded)

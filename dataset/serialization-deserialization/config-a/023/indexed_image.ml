type image = {
  width : int;
  height : int;
  palette : (int * int * int) array;
  pixels : int array array;
}

exception Codec_error of string

let fail fmt =
  Printf.ksprintf (fun message -> raise (Codec_error message)) fmt

let protect f =
  try Ok (f ()) with
  | Codec_error message -> Error message
  | Out_of_memory -> Error "Memoria insufficiente per elaborare l'immagine"

let validate image =
  if image.width < 1 || image.width > 65535 then
    fail "Larghezza non valida: %d (attesa 1..65535)" image.width;
  if image.height < 1 || image.height > 65535 then
    fail "Altezza non valida: %d (attesa 1..65535)" image.height;
  let colors = Array.length image.palette in
  if colors < 1 || colors > 256 then
    fail "Numero di colori non valido: %d (atteso 1..256)" colors;
  Array.iteri
    (fun i (r, g, b) ->
      if r < 0 || r > 255 || g < 0 || g > 255 || b < 0 || b > 255 then
        fail "Colore %d non valido: RGB (%d, %d, %d)" i r g b)
    image.palette;
  if Array.length image.pixels <> image.height then
    fail "Numero di righe incoerente: atteso %d, trovato %d"
      image.height (Array.length image.pixels);
  Array.iteri
    (fun y row ->
      if Array.length row <> image.width then
        fail "Riga %d: larghezza attesa %d, trovata %d"
          y image.width (Array.length row);
      Array.iteri
        (fun x index ->
          if index < 0 || index >= colors then
            fail "Pixel (%d, %d): indice %d fuori palette (0..%d)"
              x y index (colors - 1))
        row)
    image.pixels

(* Ogni visita produce una sequenza massimale limitata a 255 pixel. *)
let iter_runs row emit =
  let width = Array.length row in
  let x = ref 0 in
  while !x < width do
    let index = row.(!x) in
    let length = ref 1 in
    while !length < 255
          && !x + !length < width
          && row.(!x + !length) = index do
      incr length
    done;
    emit !length index;
    x := !x + !length
  done

let encode image =
  protect (fun () ->
    validate image;
    let output = Buffer.create 256 in
    let byte value = Buffer.add_char output (Char.chr value) in
    let u16 value =
      byte (value land 255);
      byte (value lsr 8)
    in
    (* Evita che Buffer segnali con Invalid_argument il superamento
       della dimensione massima delle stringhe OCaml. *)
    let reserve count =
      if count > Sys.max_string_length - Buffer.length output then
        fail "Immagine codificata troppo grande per una stringa OCaml"
    in
    Buffer.add_string output "PXL1";
    u16 image.width;
    u16 image.height;
    u16 (Array.length image.palette);
    Array.iter
      (fun (r, g, b) -> byte r; byte g; byte b)
      image.palette;
    Array.iter
      (fun row ->
        let count = ref 0 in
        iter_runs row (fun _ _ -> incr count);
        reserve (2 + (2 * !count));
        u16 !count;
        iter_runs row (fun length index -> byte length; byte index))
      image.pixels;
    Buffer.contents output)

let decode data =
  protect (fun () ->
    let size = String.length data in
    let position = ref 0 in
    let ensure count context =
      if count > size - !position then
        fail "Dati mancanti a offset %d (%s): richiesti %d byte, disponibili %d"
          !position context count (size - !position)
    in
    let byte context =
      ensure 1 context;
      let value = Char.code data.[!position] in
      incr position;
      value
    in
    let u16 context =
      let low = byte context in
      let high = byte context in
      low lor (high lsl 8)
    in
    ensure 4 "firma PXL1";
    if String.sub data 0 4 <> "PXL1" then
      fail "Firma non valida: attesa PXL1";
    position := 4;
    let width = u16 "larghezza" in
    let height = u16 "altezza" in
    let colors = u16 "numero di colori" in
    if width = 0 then fail "Larghezza non valida: 0";
    if height = 0 then fail "Altezza non valida: 0";
    if colors < 1 || colors > 256 then
      fail "Numero di colori non valido: %d (atteso 1..256)" colors;
    ensure (3 * colors) "palette RGB";
    let palette = Array.init colors (fun _ ->
      let r = byte "componente R" in
      let g = byte "componente G" in
      let b = byte "componente B" in
      (r, g, b))
    in
    let pixels = Array.init height (fun y ->
      let context = Printf.sprintf "riga %d" y in
      let count = u16 (context ^ ": numero di sequenze") in
      if count = 0 then
        fail "Riga %d: numero di sequenze nullo" y;
      if count > width then
        fail "Riga %d: %d sequenze superano la larghezza %d"
          y count width;
      ensure (2 * count) (context ^ ": coppie lunghezza/indice");
      (* Prima valida tutte le coppie, poi alloca la riga. *)
      let start = !position in
      let total = ref 0 in
      for run = 0 to count - 1 do
        let length = byte "lunghezza della sequenza" in
        let index = byte "indice della sequenza" in
        if length = 0 then
          fail "Riga %d, sequenza %d: lunghezza nulla" y run;
        if index >= colors then
          fail "Riga %d, sequenza %d: indice %d fuori palette (0..%d)"
            y run index (colors - 1);
        if length > width - !total then
          fail "Riga %d, sequenza %d: somma delle lunghezze superiore a %d"
            y run width;
        total := !total + length
      done;
      if !total <> width then
        fail "Riga %d: somma delle lunghezze %d, larghezza attesa %d"
          y !total width;
      let row = Array.make width 0 in
      let x = ref 0 in
      for run = 0 to count - 1 do
        let offset = start + (2 * run) in
        let length = Char.code data.[offset] in
        let index = Char.code data.[offset + 1] in
        Array.fill row !x length index;
        x := !x + length
      done;
      row)
    in
    if !position <> size then
      fail "Dati eccedenti: %d byte dopo l'ultima riga" (size - !position);
    { width; height; palette; pixels })

type color = int * int * int

type image = {
  width : int;
  height : int;
  palette : color array;
  pixels : int array array;
}

exception Invalid_data of string

let fail fmt =
  Printf.ksprintf (fun message -> raise (Invalid_data message)) fmt

let protect f =
  try Ok (f ()) with Invalid_data message -> Error message

let valid_byte n = n >= 0 && n <= 255

(* Visita le sequenze massimali, spezzandole quando raggiungono 255. *)
let iter_runs row emit =
  let width = Array.length row in
  let x = ref 0 in
  while !x < width do
    let index = row.(!x) in
    let length = ref 1 in
    while !length < 255 && !x + !length < width
          && row.(!x + !length) = index do
      incr length
    done;
    emit !length index;
    x := !x + !length
  done

let encode image =
  protect (fun () ->
    if image.width < 1 || image.width > 65535 then
      fail "Largezza non valida: %d (attesa 1..65535)" image.width;
    if image.height < 1 || image.height > 65535 then
      fail "Altezza non valida: %d (attesa 1..65535)" image.height;
    let colors = Array.length image.palette in
    if colors < 1 || colors > 256 then
      fail "Numero di colori non valido: %d (atteso 1..256)" colors;
    Array.iteri (fun i (r, g, b) ->
      if not (valid_byte r && valid_byte g && valid_byte b) then
        fail "Colore %d: componenti RGB fuori dall'intervallo 0..255" i
    ) image.palette;
    if Array.length image.pixels <> image.height then
      fail "Numero di righe incoerente: atteso %d, trovato %d"
        image.height (Array.length image.pixels);
    let total_size = ref (10 + 3 * colors) in
    let add_size n =
      if n > Sys.max_string_length - !total_size then
        fail "Rappresentazione binaria troppo grande per una stringa OCaml";
      total_size := !total_size + n
    in
    let counts = Array.mapi (fun y row ->
      if Array.length row <> image.width then
        fail "Riga %d: larghezza incoerente, attesa %d, trovata %d"
          y image.width (Array.length row);
      Array.iteri (fun x index ->
        if index < 0 || index >= colors then
          fail "Pixel (%d,%d): indice %d fuori palette" x y index
      ) row;
      let count = ref 0 in
      iter_runs row (fun _ _ -> incr count);
      add_size (2 + 2 * !count);
      !count
    ) image.pixels in
    let buffer = Buffer.create (min !total_size 65536) in
    let byte n = Buffer.add_char buffer (Char.chr n) in
    let u16 n = byte (n land 255); byte (n lsr 8) in
    Buffer.add_string buffer "PXL1";
    u16 image.width;
    u16 image.height;
    u16 colors;
    Array.iter (fun (r, g, b) -> byte r; byte g; byte b) image.palette;
    Array.iteri (fun y row ->
      u16 counts.(y);
      iter_runs row (fun length index -> byte length; byte index)
    ) image.pixels;
    Buffer.contents buffer)

let decode data =
  protect (fun () ->
    let size = String.length data in
    let pos = ref 0 in
    let require n context =
      if n > size - !pos then
        fail "Dati mancanti a offset %d (%s): necessari %d byte, disponibili %d"
          !pos context n (size - !pos)
    in
    let byte context =
      require 1 context;
      let value = Char.code data.[!pos] in
      incr pos;
      value
    in
    let u16 context =
      let low = byte context in
      let high = byte context in
      low lor (high lsl 8)
    in
    require 4 "firma PXL1";
    if String.sub data 0 4 <> "PXL1" then
      fail "Firma non valida: attesa PXL1";
    pos := 4;
    let width = u16 "larghezza" in
    let height = u16 "altezza" in
    let colors = u16 "numero di colori" in
    if width = 0 then fail "Largezza non valida: 0";
    if height = 0 then fail "Altezza non valida: 0";
    if colors < 1 || colors > 256 then
      fail "Numero di colori non valido: %d (atteso 1..256)" colors;
    require (3 * colors) "palette RGB";
    let palette = Array.init colors (fun _ ->
      let r = byte "componente R" in
      let g = byte "componente G" in
      let b = byte "componente B" in
      (r, g, b)
    ) in
    let rows_start = !pos in
    let read_row y destination =
      let count = u16 (Printf.sprintf "numero di sequenze della riga %d" y) in
      if count = 0 then fail "Riga %d: nessuna sequenza" y;
      if count > width then
        fail "Riga %d: %d sequenze superano la larghezza %d" y count width;
      require (2 * count) (Printf.sprintf "sequenze della riga %d" y);
      let x = ref 0 in
      for run = 0 to count - 1 do
        let length = byte "lunghezza della sequenza" in
        let index = byte "indice della sequenza" in
        if length = 0 then
          fail "Riga %d, sequenza %d: lunghezza zero" y run;
        if index >= colors then
          fail "Riga %d, sequenza %d: indice %d fuori palette" y run index;
        if length > width - !x then
          fail "Riga %d, sequenza %d: somma delle lunghezze superiore a %d"
            y run width;
        (match destination with
         | None -> ()
         | Some row -> Array.fill row !x length index);
        x := !x + length
      done;
      if !x <> width then
        fail "Riga %d: somma delle lunghezze %d, attesa %d" y !x width
    in
    (* Prima verifica l'intero flusso senza allocare la matrice dei pixel. *)
    for y = 0 to height - 1 do read_row y None done;
    if !pos <> size then
      fail "Dati eccedenti: %d byte dopo l'ultima riga" (size - !pos);
    pos := rows_start;
    let pixels = Array.init height (fun y ->
      let row = Array.make width 0 in
      read_row y (Some row);
      row
    ) in
    { width; height; palette; pixels })

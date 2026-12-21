type image = {
  width : int;
  height : int;
  palette : (int * int * int) array;
  pixels : int array array;
}

exception Invalid_data of string

let fail message = raise (Invalid_data message)
let byte n = n >= 0 && n <= 255

let encode image =
  try
    let { width; height; palette; pixels } = image in
    if width < 1 || width > 65535 then fail "Larghezza fuori intervallo (1..65535)";
    if height < 1 || height > 65535 then fail "Altezza fuori intervallo (1..65535)";
    let colors = Array.length palette in
    if colors < 1 || colors > 256 then fail "La palette deve contenere da 1 a 256 colori";
    Array.iteri (fun i (r, g, b) ->
      if not (byte r && byte g && byte b) then
        fail (Printf.sprintf "Colore %d: componente RGB fuori intervallo" i)
    ) palette;
    if Array.length pixels <> height then fail "Numero di righe diverso dall'altezza";
    Array.iteri (fun y row ->
      if Array.length row <> width then
        fail (Printf.sprintf "Riga %d: lunghezza diversa dalla larghezza" y);
      Array.iteri (fun x index ->
        if index < 0 || index >= colors then
          fail (Printf.sprintf "Pixel (%d,%d): indice fuori palette" x y)
      ) row
    ) pixels;
    let out = Buffer.create 256 in
    let add_byte n = Buffer.add_char out (Char.chr n) in
    let add_u16 n = add_byte (n land 255); add_byte (n lsr 8) in
    Buffer.add_string out "PXL1";
    add_u16 width;
    add_u16 height;
    add_u16 colors;
    Array.iter (fun (r, g, b) -> add_byte r; add_byte g; add_byte b) palette;
    Array.iter (fun row ->
      let runs = ref [] in
      let pos = ref 0 in
      while !pos < width do
        let index = row.(!pos) in
        let len = ref 1 in
        while !len < 255 && !pos + !len < width && row.(!pos + !len) = index do
          incr len
        done;
        runs := (!len, index) :: !runs;
        pos := !pos + !len
      done;
      add_u16 (List.length !runs);
      List.iter (fun (len, index) -> add_byte len; add_byte index) (List.rev !runs)
    ) pixels;
    Ok (Buffer.contents out)
  with Invalid_data message -> Error message

let decode data =
  try
    let size = String.length data in
    let pos = ref 0 in
    let read_byte context =
      if !pos >= size then fail ("Dati mancanti: " ^ context);
      let value = Char.code data.[!pos] in
      incr pos;
      value
    in
    let read_u16 context =
      let lo = read_byte context in
      let hi = read_byte context in
      lo lor (hi lsl 8)
    in
    if size < 4 then fail "Dati mancanti: intestazione PXL1";
    if String.sub data 0 4 <> "PXL1" then fail "Intestazione PXL1 non valida";
    pos := 4;
    let width = read_u16 "larghezza" in
    let height = read_u16 "altezza" in
    let colors = read_u16 "numero di colori" in
    if width = 0 || height = 0 then fail "Le dimensioni devono essere positive";
    if colors < 1 || colors > 256 then fail "Numero di colori fuori intervallo (1..256)";
    let palette = Array.init colors (fun _ ->
      let r = read_byte "palette" in
      let g = read_byte "palette" in
      let b = read_byte "palette" in
      (r, g, b)
    ) in
    (* Validate all rows before allocating the potentially large pixel matrix. *)
    let rows_start = !pos in
    for y = 0 to height - 1 do
      let count = read_u16 (Printf.sprintf "numero di sequenze della riga %d" y) in
      if count = 0 || count > width then
        fail (Printf.sprintf "Riga %d: numero di sequenze non valido" y);
      let total = ref 0 in
      for _ = 1 to count do
        let len = read_byte (Printf.sprintf "lunghezza sequenza della riga %d" y) in
        let index = read_byte (Printf.sprintf "indice sequenza della riga %d" y) in
        if len = 0 then fail (Printf.sprintf "Riga %d: sequenza di lunghezza zero" y);
        if index >= colors then fail (Printf.sprintf "Riga %d: indice fuori palette" y);
        total := !total + len;
        if !total > width then fail (Printf.sprintf "Riga %d: sequenze oltre la larghezza" y)
      done;
      if !total <> width then fail (Printf.sprintf "Riga %d: somma delle sequenze diversa dalla larghezza" y)
    done;
    if !pos <> size then fail "Dati eccedenti dopo l'ultima riga";
    pos := rows_start;
    let pixels = Array.init height (fun _ ->
      let count = read_u16 "numero di sequenze" in
      let row = Array.make width 0 in
      let x = ref 0 in
      for _ = 1 to count do
        let len = read_byte "lunghezza sequenza" in
        let index = read_byte "indice sequenza" in
        Array.fill row !x len index;
        x := !x + len
      done;
      row
    ) in
    Ok { width; height; palette; pixels }
  with Invalid_data message -> Error message

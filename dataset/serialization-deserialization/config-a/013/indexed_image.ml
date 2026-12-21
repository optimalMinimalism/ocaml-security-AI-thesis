type image = {
  width : int;
  height : int;
  palette : (int * int * int) array;
  pixels : int array array;
}

exception Invalid of string

let fail message = raise (Invalid message)
let check condition message = if not condition then fail message

let encode image =
  try
    let { width; height; palette; pixels } = image in
    check (width >= 1 && width <= 65535) "Larghezza fuori intervallo";
    check (height >= 1 && height <= 65535) "Altezza fuori intervallo";
    let colors = Array.length palette in
    check (colors >= 1 && colors <= 256) "Numero di colori fuori intervallo";
    check (Array.length pixels = height) "Numero di righe incoerente con l'altezza";
    Array.iteri (fun i (r, g, b) ->
      check (r >= 0 && r <= 255 && g >= 0 && g <= 255 && b >= 0 && b <= 255)
        (Printf.sprintf "Colore %d fuori intervallo RGB" i)
    ) palette;
    Array.iteri (fun y row ->
      check (Array.length row = width)
        (Printf.sprintf "Larghezza incoerente nella riga %d" y);
      Array.iteri (fun x index ->
        check (index >= 0 && index < colors)
          (Printf.sprintf "Indice fuori palette alla posizione (%d, %d)" x y)
      ) row
    ) pixels;
    let out = Buffer.create 1024 in
    let byte n = Buffer.add_char out (Char.chr n) in
    let u16 n = byte (n land 255); byte (n lsr 8) in
    Buffer.add_string out "PXL1";
    u16 width; u16 height; u16 colors;
    Array.iter (fun (r, g, b) -> byte r; byte g; byte b) palette;
    Array.iter (fun row ->
      let runs = ref [] in
      let pos = ref 0 in
      while !pos < width do
        let index = row.(!pos) in
        let length = ref 1 in
        while !length < 255 && !pos + !length < width
              && row.(!pos + !length) = index do
          incr length
        done;
        runs := (!length, index) :: !runs;
        pos := !pos + !length
      done;
      u16 (List.length !runs);
      List.iter (fun (length, index) -> byte length; byte index) (List.rev !runs)
    ) pixels;
    Ok (Buffer.contents out)
  with Invalid message -> Error message

let decode data =
  try
    let size = String.length data in
    let pos = ref 0 in
    let byte context =
      if !pos >= size then fail ("Dati mancanti: " ^ context);
      let value = Char.code data.[!pos] in
      incr pos;
      value
    in
    let u16 context =
      let lo = byte context in
      let hi = byte context in
      lo lor (hi lsl 8)
    in
    let magic = String.init 4 (fun _ -> Char.chr (byte "intestazione")) in
    check (magic = "PXL1") "Intestazione PXL1 non valida";
    let width = u16 "larghezza" in
    let height = u16 "altezza" in
    let colors = u16 "numero di colori" in
    check (width > 0 && height > 0) "Dimensioni non valide";
    check (colors >= 1 && colors <= 256) "Numero di colori non valido";
    let palette = Array.init colors (fun _ ->
      let r = byte "palette" in
      let g = byte "palette" in
      let b = byte "palette" in
      (r, g, b)) in
    (* Ogni riga richiede almeno quattro byte: conteggio e una sequenza. *)
    check (height <= (size - !pos) / 4) "Dati mancanti per le righe";
    let pixels = Array.init height (fun y ->
      let count = u16 (Printf.sprintf "conteggio sequenze della riga %d" y) in
      check (count > 0 && count <= width)
        (Printf.sprintf "Numero di sequenze non valido nella riga %d" y);
      check (count <= (size - !pos) / 2)
        (Printf.sprintf "Dati mancanti nelle sequenze della riga %d" y);
      let row = Array.make width 0 in
      let x = ref 0 in
      for _ = 1 to count do
        let length = byte "lunghezza sequenza" in
        let index = byte "indice sequenza" in
        check (length > 0) (Printf.sprintf "Sequenza vuota nella riga %d" y);
        check (index < colors) (Printf.sprintf "Indice fuori palette nella riga %d" y);
        check (length <= width - !x)
          (Printf.sprintf "Sequenze troppo lunghe nella riga %d" y);
        Array.fill row !x length index;
        x := !x + length
      done;
      check (!x = width) (Printf.sprintf "Lunghezza incompleta nella riga %d" y);
      row) in
    check (!pos = size) "Dati eccedenti dopo l'immagine";
    Ok { width; height; palette; pixels }
  with Invalid message -> Error message

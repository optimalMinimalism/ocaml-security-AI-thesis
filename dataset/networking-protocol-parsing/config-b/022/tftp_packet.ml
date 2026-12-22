type option_pair = string * string

type request = {
  filename : string;
  mode : string;
  options : option_pair list;
}

type packet =
  | RRQ of request
  | WRQ of request
  | DATA of { block : int; data : string }
  | ACK of { block : int }
  | ERROR of { code : int; message : string }
  | OACK of option_pair list

type error = {
  offset : int;
  description : string;
}

exception Invalid_packet of error

let parse bytes =
  let length = String.length bytes in
  let position = ref 0 in
  let fail offset description =
    raise (Invalid_packet { offset; description })
  in
  let read_u16 label =
    if length - !position < 2 then
      fail length (label ^ " troncato: sono necessari due byte");
    let high = Char.code bytes.[!position] in
    let low = Char.code bytes.[!position + 1] in
    position := !position + 2;
    (high lsl 8) lor low
  in
  let read_text label =
    let start = !position in
    while !position < length && bytes.[!position] <> '\000' do
      incr position
    done;
    if !position = length then
      fail length (label ^ " troncato: manca il terminatore zero");
    let text = String.sub bytes start (!position - start) in
    incr position;
    text
  in
  let require_end () =
    if !position <> length then
      fail !position "Byte superflui dopo la fine del pacchetto"
  in
  let read_options () =
    let rec loop reversed =
      if !position = length then List.rev reversed
      else
        let name = String.lowercase_ascii (read_text "Nome opzione") in
        if !position = length then
          fail length "Coppia di opzioni incompleta: manca il valore";
        let value = read_text "Valore opzione" in
        loop ((name, value) :: reversed)
    in
    loop []
  in
  let read_request () =
    let filename = read_text "Nome del file" in
    let mode = String.lowercase_ascii (read_text "Modalità") in
    let options = read_options () in
    { filename; mode; options }
  in
  try
    let opcode = read_u16 "Opcode" in
    let packet =
      match opcode with
      | 1 -> RRQ (read_request ())
      | 2 -> WRQ (read_request ())
      | 3 ->
          let block = read_u16 "Numero di blocco" in
          let data = String.sub bytes !position (length - !position) in
          DATA { block; data }
      | 4 ->
          let block = read_u16 "Numero di blocco" in
          require_end ();
          ACK { block }
      | 5 ->
          let code = read_u16 "Codice di errore" in
          let message = read_text "Messaggio di errore" in
          require_end ();
          ERROR { code; message }
      | 6 ->
          if !position = length then
            fail length "OACK incompleto: manca una coppia di opzioni";
          OACK (read_options ())
      | unknown ->
          fail 0 (Printf.sprintf "Opcode TFTP sconosciuto: %d" unknown)
    in
    Ok packet
  with Invalid_packet error -> Error error

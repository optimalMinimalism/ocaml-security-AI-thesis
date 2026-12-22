type option_pair = string * string

type request = {
  filename : string;
  mode : string;
  options : option_pair list;
}

type packet =
  | Rrq of request
  | Wrq of request
  | Data of { block : int; data : string }
  | Ack of int
  | Error of { code : int; message : string }
  | Oack of option_pair list

type error = {
  offset : int;
  description : string;
}

exception Parse_error of error

let fail offset description =
  raise (Parse_error { offset; description })

let parse bytes =
  let length = String.length bytes in
  let read_u16 offset field =
    if length - offset < 2 then
      fail length (field ^ " troncato: sono necessari due byte");
    let high = Char.code bytes.[offset] in
    let low = Char.code bytes.[offset + 1] in
    ((high lsl 8) lor low, offset + 2)
  in
  let read_text offset field =
    match String.index_from_opt bytes offset '\000' with
    | None ->
        fail length (field ^ " troncato: manca il terminatore zero")
    | Some terminator ->
        (String.sub bytes offset (terminator - offset), terminator + 1)
  in
  let require_nonempty offset field value =
    if value = "" then fail offset (field ^ " vuoto")
  in
  let require_end offset =
    if offset <> length then
      fail offset "Byte aggiuntivi dopo la fine del pacchetto"
  in
  let read_options offset =
    let rec loop offset reversed =
      if offset = length then List.rev reversed
      else
        let name, next = read_text offset "Nome dell'opzione" in
        require_nonempty offset "Nome dell'opzione" name;
        if next = length then
          fail next
            ("Coppia di opzioni incompleta: manca il valore per " ^ name);
        let value, next =
          read_text next ("Valore dell'opzione " ^ name)
        in
        loop next ((String.lowercase_ascii name, value) :: reversed)
    in
    loop offset []
  in
  let read_request offset =
    let filename, next = read_text offset "Nome del file" in
    require_nonempty offset "Nome del file" filename;
    let mode, after_mode = read_text next "Modalità" in
    require_nonempty next "Modalità" mode;
    let options = read_options after_mode in
    { filename; mode = String.lowercase_ascii mode; options }
  in
  try
    let opcode, next = read_u16 0 "Opcode" in
    let packet =
      match opcode with
      | 1 -> Rrq (read_request next)
      | 2 -> Wrq (read_request next)
      | 3 ->
          let block, payload_start = read_u16 next "Numero di blocco" in
          let data =
            String.sub bytes payload_start (length - payload_start)
          in
          Data { block; data }
      | 4 ->
          let block, after_block = read_u16 next "Numero di blocco" in
          require_end after_block;
          Ack block
      | 5 ->
          let code, message_start = read_u16 next "Codice di errore" in
          let message, after_message =
            read_text message_start "Messaggio di errore"
          in
          require_end after_message;
          Error { code; message }
      | 6 ->
          if next = length then
            fail next "OACK incompleto: manca una coppia di opzioni";
          Oack (read_options next)
      | unknown ->
          fail 0 (Printf.sprintf "Opcode TFTP sconosciuto: %d" unknown)
    in
    Ok packet
  with Parse_error error -> Stdlib.Error error

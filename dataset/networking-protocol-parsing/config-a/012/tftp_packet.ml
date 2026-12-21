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

type error = { offset : int; description : string }

let parse datagram =
  let length = String.length datagram in
  let fail offset description = Error { offset; description } in
  let u16 offset description =
    if length - offset < 2 then fail length description
    else
      Ok ((Char.code datagram.[offset] lsl 8) lor Char.code datagram.[offset + 1])
  in
  let field offset description =
    match String.index_from_opt datagram offset '\000' with
    | None -> fail length description
    | Some stop -> Ok (String.sub datagram offset (stop - offset), stop + 1)
  in
  let options offset =
    let rec loop pos acc =
      if pos = length then Ok (List.rev acc)
      else
        match field pos "Nome dell'opzione non terminato" with
        | Error _ as err -> err
        | Ok (name, value_pos) ->
            if name = "" then fail pos "Nome dell'opzione vuoto"
            else if value_pos = length then fail value_pos "Valore dell'opzione mancante"
            else
              match field value_pos "Valore dell'opzione non terminato" with
              | Error _ as err -> err
              | Ok (value, next) ->
                  if value = "" then fail value_pos "Valore dell'opzione vuoto"
                  else loop next ((String.lowercase_ascii name, value) :: acc)
    in
    loop offset []
  in
  let request make =
    match field 2 "Nome del file non terminato" with
    | Error _ as err -> err
    | Ok (filename, mode_pos) ->
        if filename = "" then fail 2 "Nome del file vuoto"
        else
          match field mode_pos "Modalità non terminata" with
          | Error _ as err -> err
          | Ok (mode, option_pos) ->
              if mode = "" then fail mode_pos "Modalità vuota"
              else
                match options option_pos with
                | Error _ as err -> err
                | Ok options ->
                    Ok (make { filename; mode = String.lowercase_ascii mode; options })
  in
  match u16 0 "Opcode troncato" with
  | Error _ as err -> err
  | Ok 1 -> request (fun r -> RRQ r)
  | Ok 2 -> request (fun r -> WRQ r)
  | Ok 3 ->
      (match u16 2 "Numero di blocco DATA troncato" with
       | Error _ as err -> err
       | Ok block -> Ok (DATA { block; data = String.sub datagram 4 (length - 4) }))
  | Ok 4 ->
      (match u16 2 "Numero di blocco ACK troncato" with
       | Error _ as err -> err
       | Ok block ->
           if length <> 4 then fail 4 "Byte aggiuntivi dopo ACK"
           else Ok (ACK { block }))
  | Ok 5 ->
      (match u16 2 "Codice di errore troncato" with
       | Error _ as err -> err
       | Ok code ->
           match field 4 "Messaggio di errore non terminato" with
           | Error _ as err -> err
           | Ok (message, next) ->
               if next <> length then fail next "Byte aggiuntivi dopo il messaggio di errore"
               else Ok (ERROR { code; message }))
  | Ok 6 ->
      if length = 2 then fail 2 "OACK privo di opzioni"
      else
        (match options 2 with
         | Error _ as err -> err
         | Ok pairs -> Ok (OACK pairs))
  | Ok _ -> fail 0 "Opcode sconosciuto"

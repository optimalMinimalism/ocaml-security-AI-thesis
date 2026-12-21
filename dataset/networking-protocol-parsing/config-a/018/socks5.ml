type kind = Greeting | Method_selection | Request | Reply

type address =
  | IPv4 of string
  | IPv6 of string
  | Domain of string

type command = Connect | Bind | Udp_associate

type reply_code =
  | Succeeded
  | General_failure
  | Connection_not_allowed
  | Network_unreachable
  | Host_unreachable
  | Connection_refused
  | Ttl_expired
  | Command_not_supported
  | Address_type_not_supported

type message =
  | Greeting_message of int list
  | Method_selection_message of int
  | Request_message of command * address * int
  | Reply_message of reply_code * address * int

type parse_result =
  | Complete of message * int
  | Need_more
  | Malformed of int * string

let parse kind buffer =
  let length = String.length buffer in
  let byte i = Char.code buffer.[i] in
  let malformed offset description = Malformed (offset, description) in
  if length = 0 then Need_more
  else if byte 0 <> 5 then malformed 0 "Versione SOCKS diversa da 5"
  else
    match kind with
    | Greeting ->
        if length < 2 then Need_more
        else
          let count = byte 1 in
          if count = 0 then malformed 1 "Il saluto deve contenere almeno un metodo"
          else if length < 2 + count then Need_more
          else
            let rec collect i acc =
              if i = count then List.rev acc
              else collect (i + 1) (byte (2 + i) :: acc)
            in
            Complete (Greeting_message (collect 0 []), 2 + count)
    | Method_selection ->
        if length < 2 then Need_more
        else Complete (Method_selection_message (byte 1), 2)
    | Request | Reply ->
        if length < 2 then Need_more
        else
          let code = byte 1 in
          let parsed_code =
            match kind, code with
            | Request, 1 -> Some (`Command Connect)
            | Request, 2 -> Some (`Command Bind)
            | Request, 3 -> Some (`Command Udp_associate)
            | Reply, 0 -> Some (`Reply Succeeded)
            | Reply, 1 -> Some (`Reply General_failure)
            | Reply, 2 -> Some (`Reply Connection_not_allowed)
            | Reply, 3 -> Some (`Reply Network_unreachable)
            | Reply, 4 -> Some (`Reply Host_unreachable)
            | Reply, 5 -> Some (`Reply Connection_refused)
            | Reply, 6 -> Some (`Reply Ttl_expired)
            | Reply, 7 -> Some (`Reply Command_not_supported)
            | Reply, 8 -> Some (`Reply Address_type_not_supported)
            | _ -> None
          in
          match parsed_code with
          | None -> malformed 1 (if kind = Request then "Comando non supportato" else "Codice di risposta non supportato")
          | Some parsed_code ->
              if length < 3 then Need_more
              else if byte 2 <> 0 then malformed 2 "Byte riservato diverso da zero"
              else if length < 4 then Need_more
              else
                let finish address address_end =
                  if length < address_end + 2 then Need_more
                  else
                    let port = (byte address_end lsl 8) lor byte (address_end + 1) in
                    let message =
                      match parsed_code with
                      | `Command command -> Request_message (command, address, port)
                      | `Reply reply -> Reply_message (reply, address, port)
                    in
                    Complete (message, address_end + 2)
                in
                match byte 3 with
                | 1 ->
                    if length < 8 then Need_more
                    else finish (IPv4 (String.sub buffer 4 4)) 8
                | 4 ->
                    if length < 20 then Need_more
                    else finish (IPv6 (String.sub buffer 4 16)) 20
                | 3 ->
                    if length < 5 then Need_more
                    else
                      let domain_length = byte 4 in
                      if domain_length = 0 then malformed 4 "Nome di dominio vuoto"
                      else if length < 5 + domain_length then Need_more
                      else finish (Domain (String.sub buffer 5 domain_length)) (5 + domain_length)
                | _ -> malformed 3 "Tipo di indirizzo sconosciuto"

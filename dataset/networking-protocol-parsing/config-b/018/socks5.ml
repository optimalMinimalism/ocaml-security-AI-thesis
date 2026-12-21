type kind = Greeting | Method_selection | Request | Reply

type address = IPv4 of string | IPv6 of string | Domain of string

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

type method_selection = Method of int | No_acceptable_methods

type message =
  | Greeting_message of int list
  | Method_selection_message of method_selection
  | Request_message of command * address * int
  | Reply_message of reply_code * address * int

type parse_result =
  | Complete of message * int
  | Need_more
  | Malformed of int * string

exception Incomplete
exception Invalid of int * string

let parse kind buffer =
  let length = String.length buffer in
  let byte offset =
    if offset >= length then raise Incomplete;
    Char.code buffer.[offset]
  in
  let bytes offset count =
    if count > length - offset then raise Incomplete;
    String.sub buffer offset count
  in
  let version () =
    if byte 0 <> 5 then raise (Invalid (0, "expected SOCKS version 5"))
  in
  let address_and_port () =
    let atyp = byte 3 in
    let address, next =
      match atyp with
      | 1 -> (IPv4 (bytes 4 4), 8)
      | 4 -> (IPv6 (bytes 4 16), 20)
      | 3 ->
          let domain_length = byte 4 in
          (Domain (bytes 5 domain_length), 5 + domain_length)
      | _ -> raise (Invalid (3, "unknown address type"))
    in
    let high = byte next in
    let low = byte (next + 1) in
    (address, (high lsl 8) lor low, next + 2)
  in
  try
    version ();
    match kind with
    | Greeting ->
        let count = byte 1 in
        if count = 0 then raise (Invalid (1, "greeting must contain at least one method"));
        let methods = bytes 2 count in
        let rec collect i acc =
          if i < 0 then acc
          else collect (i - 1) (Char.code methods.[i] :: acc)
        in
        Complete (Greeting_message (collect (count - 1) []), 2 + count)
    | Method_selection ->
        let method_byte = byte 1 in
        let selection =
          if method_byte = 255 then No_acceptable_methods else Method method_byte
        in
        Complete (Method_selection_message selection, 2)
    | Request ->
        let command =
          match byte 1 with
          | 1 -> Connect
          | 2 -> Bind
          | 3 -> Udp_associate
          | _ -> raise (Invalid (1, "unsupported command"))
        in
        if byte 2 <> 0 then raise (Invalid (2, "reserved byte must be zero"));
        let address, port, consumed = address_and_port () in
        Complete (Request_message (command, address, port), consumed)
    | Reply ->
        let code =
          match byte 1 with
          | 0 -> Succeeded
          | 1 -> General_failure
          | 2 -> Connection_not_allowed
          | 3 -> Network_unreachable
          | 4 -> Host_unreachable
          | 5 -> Connection_refused
          | 6 -> Ttl_expired
          | 7 -> Command_not_supported
          | 8 -> Address_type_not_supported
          | _ -> raise (Invalid (1, "unsupported reply code"))
        in
        if byte 2 <> 0 then raise (Invalid (2, "reserved byte must be zero"));
        let address, port, consumed = address_and_port () in
        Complete (Reply_message (code, address, port), consumed)
  with
  | Incomplete -> Need_more
  | Invalid (offset, description) -> Malformed (offset, description)

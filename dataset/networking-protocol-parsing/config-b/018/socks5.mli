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

val parse : kind -> string -> parse_result

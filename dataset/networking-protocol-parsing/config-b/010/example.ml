open Http_decoder

let print_fields fields =
  List.iter (fun (name, value) -> Printf.printf "  %s: %s\n" name value) fields

let print_event = function
  | Headers (i, code, reason, fields) ->
      Printf.printf "Headers %d: %d %s\n" i code reason;
      print_fields fields
  | Body (i, bytes) -> Printf.printf "Body %d: %S\n" i bytes
  | Trailers (i, fields) -> Printf.printf "Trailers %d:\n" i; print_fields fields
  | End_response i -> Printf.printf "End_response %d\n" i
  | Error (offset, reason) -> Printf.printf "Error at %Ld: %s\n" offset reason

let () =
  let decoder = create [Other; Other] in
  let fragments = [
    "HTTP/1.1 103 Early Hi";
    "nts\r\nLink: </style.css>; rel=preload\r\n\r\nHTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n5\r\nHe";
    "llo\r\n0\r\nDigest: example\r\n\r\nHTTP/1.1 200 OK\r\nContent-Length: 3\r\n\r\nBye"
  ] in
  List.iter (fun fragment -> List.iter print_event (feed decoder fragment)) fragments;
  List.iter print_event (finish decoder)

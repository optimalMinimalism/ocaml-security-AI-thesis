open Http_decoder

let print_fields fields =
  List.iter (fun (name, value) -> Printf.printf "  %s: %s\n" name value) fields

let print_event = function
  | Headers { index; code; reason; fields } ->
      Printf.printf "Headers[%d] %d %S\n" index code reason;
      print_fields fields
  | Body { index; bytes } -> Printf.printf "Body[%d] %S\n" index bytes
  | Trailers { index; fields } ->
      Printf.printf "Trailers[%d]\n" index;
      print_fields fields
  | End_response { index } -> Printf.printf "End_response[%d]\n" index
  | Error { offset; reason } -> Printf.printf "Error@%Ld: %s\n" offset reason

let () =
  let decoder = create [Other; Other] in
  let fragments = [
    "HTTP/1.1 103 Early Hi";
    "nts\r\nLink: </style.css>; rel=preload\r\n\r\nHTTP/1.1 200 OK\r\nTrans";
    "fer-Encoding: chunked\r\n\r\n4;ignored=yes\r\nWi";
    "ki\r";
    "\n5\r\nped";
    "ia\r\n0\r\nX-Checksum: example\r\n\r\nHTTP/1.1 200 OK\r\nContent-Length: 5\r\n\r\nhe";
    "llo"
  ] in
  List.iter (fun fragment -> List.iter print_event (feed decoder fragment)) fragments;
  List.iter print_event (finish decoder)

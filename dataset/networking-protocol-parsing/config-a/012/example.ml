open Tftp_packet

let show datagram =
  match parse datagram with
  | Ok (RRQ { filename; mode; options }) ->
      Printf.printf "RRQ: file=%s mode=%s\n" filename mode;
      List.iter (fun (name, value) -> Printf.printf "  %s=%s\n" name value) options
  | Ok (DATA { block; data }) ->
      Printf.printf "DATA: block=%d bytes=%d\n" block (String.length data)
  | Ok _ -> print_endline "Altro pacchetto"
  | Error { offset; description } ->
      Printf.eprintf "Errore al byte %d: %s\n" offset description

let () =
  show "\000\001example.txt\000OCTET\000blksize\0001024\000";
  show "\000\003\000\001Hello"

let show input =
  match Tftp_packet.parse input with
  | Error { offset; description } ->
      Printf.printf "Errore al byte %d: %s\n" offset description
  | Ok (Tftp_packet.RRQ { filename; mode; options }) ->
      Printf.printf "RRQ: file=%s mode=%s\n" filename mode;
      List.iter (fun (name, value) -> Printf.printf "  %s=%s\n" name value) options
  | Ok (Tftp_packet.DATA { block; data }) ->
      Printf.printf "DATA: block=%d payload=%S\n" block data
  | Ok _ -> print_endline "Altro pacchetto"

let () =
  show "\000\001example.txt\000OCTET\000BLKSIZE\0001024\000";
  show "\000\003\000\001hello"

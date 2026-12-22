let show bytes =
  match Tftp_packet.parse bytes with
  | Ok (Tftp_packet.Rrq request) ->
      Printf.printf "RRQ: file=%S mode=%S\n" request.filename request.mode;
      List.iter
        (fun (name, value) -> Printf.printf "  %s=%S\n" name value)
        request.options
  | Ok (Tftp_packet.Data { block; data }) ->
      Printf.printf "DATA: blocco=%d byte=%d contenuto=%S\n"
        block (String.length data) data
  | Ok _ -> Printf.printf "Altro pacchetto TFTP valido\n"
  | Error error ->
      Printf.eprintf "Errore al byte %d: %s\n"
        error.offset error.description;
      exit 1

let () =
  let rrq =
    "\000\001" ^ "example.bin\000" ^ "OcTeT\000"
    ^ "BLKSIZE\000" ^ "1024\000"
  in
  let data = "\000\003\000\001" ^ "ABC\000\255" in
  show rrq;
  show data

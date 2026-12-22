let write_uint32_be buffer offset value =
  for i = 0 to 3 do
    let shift = (3 - i) * 8 in
    let octet =
      Int64.(to_int (logand (shift_right_logical value shift) 255L))
    in
    Bytes.set buffer (offset + i) (Char.chr octet)
  done

let () =
  let buffer = Bytes.make 48 '\000' in
  (* LI = 0, versione = 4, modalità = 4 (server). *)
  Bytes.set buffer 0 (Char.chr ((4 lsl 3) lor 4));
  Bytes.set buffer 1 (Char.chr 2);
  Bytes.set buffer 2 (Char.chr 6);
  Bytes.set buffer 3 (Char.chr 236); (* precision = -20 *)
  Bytes.blit_string "GPS\000" 0 buffer 12 4;
  (* Unix 1700000000.5: secondi NTP = Unix + 2208988800. *)
  write_uint32_be buffer 40 3908988800L;
  write_uint32_be buffer 44 2147483648L;
  match Ntp_packet.parse ~reference_unix:1700000000.
          (Bytes.to_string buffer) with
  | Error error ->
      prerr_endline (Ntp_packet.string_of_error error);
      exit 1
  | Ok packet ->
      match packet.transmit_timestamp.unix with
      | None -> print_endline "Timestamp di trasmissione assente"
      | Some time -> Printf.printf "Trasmissione Unix: %.6f\n" time

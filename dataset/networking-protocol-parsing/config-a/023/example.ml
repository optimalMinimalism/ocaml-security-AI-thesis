let set_u32_be bytes offset value =
  for i = 0 to 3 do
    let shift = 8 * (3 - i) in
    let byte =
      Int64.to_int
        (Int64.logand (Int64.shift_right_logical value shift) 255L)
    in
    Bytes.set bytes (offset + i) (Char.chr byte)
  done

let () =
  let bytes = Bytes.make 48 '\000' in
  (* LI = 0, versione = 4, modalità = 4 (server). *)
  Bytes.set bytes 0 (Char.chr ((4 lsl 3) lor 4));
  Bytes.set bytes 1 (Char.chr 2);
  Bytes.set bytes 2 (Char.chr 6);
  Bytes.set bytes 3 (Char.chr 236); (* precisione: -20 *)
  Bytes.blit_string "GPS\000" 0 bytes 12 4;
  (* Unix 1700000000.5: secondi NTP = Unix + 2208988800. *)
  set_u32_be bytes 40 3908988800L;
  set_u32_be bytes 44 2147483648L;
  match
    Ntp_packet.parse ~reference_unix:1700000000.
      (Bytes.to_string bytes)
  with
  | Error error ->
      prerr_endline (Ntp_packet.error_to_string error);
      exit 1
  | Ok packet ->
      match packet.transmit_timestamp.unix with
      | None -> print_endline "Timestamp di trasmissione assente"
      | Some unix -> Printf.printf "Trasmissione Unix: %.6f\n" unix

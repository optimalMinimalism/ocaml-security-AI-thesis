let () =
  let datagram = Bytes.make 48 '\000' in
  Bytes.set datagram 0 (Char.chr 0x23);
  (* 2208988801 NTP seconds is Unix second 1, in era 0. *)
  let seconds = 2208988801L in
  for i = 0 to 3 do
    let shift = (3 - i) * 8 in
    let value = Int64.(to_int (logand (shift_right_logical seconds shift) 0xffL)) in
    Bytes.set datagram (40 + i) (Char.chr value)
  done;
  match Ntp_packet.parse ~reference_unix:1.0 (Bytes.to_string datagram) with
  | Error error -> prerr_endline (Ntp_packet.string_of_error error)
  | Ok packet ->
      match packet.transmit_timestamp.unix with
      | None -> print_endline "Transmit timestamp not set"
      | Some time -> Printf.printf "Transmit Unix time: %.6f\n" time

(* Run with: dune exec ./example.exe *)
let () =
  let bytes = Bytes.make 48 '\000' in
  Bytes.set bytes 0 (Char.chr 0x23);
  (* 2208988801 NTP seconds is Unix second 1. *)
  List.iteri (fun i n -> Bytes.set bytes (40 + i) (Char.chr n))
    [0x83; 0xaa; 0x7e; 0x81];
  match Ntp_packet.parse ~reference_unix:1.0 (Bytes.to_string bytes) with
  | Error error -> prerr_endline (Ntp_packet.error_to_string error)
  | Ok packet ->
      match packet.transmit_unix with
      | None -> print_endline "Transmit timestamp is unset"
      | Some time -> Printf.printf "Transmit Unix time: %.6f\n" time

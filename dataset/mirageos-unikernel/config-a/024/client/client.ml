open Lwt.Infix

let ntp_epoch_offset = 2_208_988_800L
let unsigned32 value = Int64.logand (Int64.of_int32 value) 0xffff_ffffL

let put_client_timestamp packet =
  let now = Unix.gettimeofday () in
  let seconds = floor now in
  let fraction = Int64.of_float ((now -. seconds) *. 4_294_967_296.) in
  Cstruct.BE.set_uint32 packet 40
    (Int64.to_int32 (Int64.add (Int64.of_float seconds) ntp_epoch_offset));
  Cstruct.BE.set_uint32 packet 44 (Int64.to_int32 fraction)

let print_timestamp name packet offset =
  let seconds = unsigned32 (Cstruct.BE.get_uint32 packet offset) in
  let fraction = unsigned32 (Cstruct.BE.get_uint32 packet (offset + 4)) in
  let posix_seconds = Int64.sub seconds ntp_epoch_offset in
  let time = Unix.gmtime (Int64.to_float posix_seconds) in
  Printf.printf
    "%s: NTP=%Ld + %Ld/2^32; POSIX=%.9f; UTC=%04d-%02d-%02dT%02d:%02d:%02dZ\n"
    name seconds fraction
    (Int64.to_float posix_seconds +. Int64.to_float fraction /. 4_294_967_296.)
    (time.Unix.tm_year + 1900) (time.Unix.tm_mon + 1) time.Unix.tm_mday
    time.Unix.tm_hour time.Unix.tm_min time.Unix.tm_sec

let run address port =
  let socket = Lwt_unix.socket Unix.PF_INET Unix.SOCK_DGRAM 0 in
  Lwt.finalize
    (fun () ->
      Lwt_unix.connect socket
        (Unix.ADDR_INET (Unix.inet_addr_of_string address, port))
      >>= fun () ->
      let request = Cstruct.create 48 in
      Cstruct.memset request 0;
      Cstruct.set_uint8 request 0 0x23;
      Cstruct.set_uint8 request 2 6;
      put_client_timestamp request;
      let wire = Cstruct.to_bytes request in
      Lwt_unix.send socket wire 0 48 [] >>= fun sent ->
      if sent <> 48 then Lwt.fail_with "Incomplete UDP send"
      else
        let buffer = Bytes.create 512 in
        Lwt.pick [
          (Lwt_unix.recv socket buffer 0 (Bytes.length buffer) []);
          (Lwt_unix.sleep 5. >>= fun () -> Lwt.fail_with "SNTP timeout");
        ] >>= fun length ->
        if length <> 48 then Lwt.fail_with "Expected a 48-byte response"
        else
          let response = Cstruct.of_bytes (Bytes.sub buffer 0 length) in
          if Cstruct.get_uint8 response 0 <> 0x24 then
            Lwt.fail_with "Unexpected server header"
          else if Cstruct.to_string (Cstruct.sub response 24 8)
                  <> Cstruct.to_string (Cstruct.sub request 40 8) then
            Lwt.fail_with "Originate timestamp mismatch"
          else begin
            print_timestamp "originate" response 24;
            print_timestamp "receive" response 32;
            print_timestamp "transmit" response 40;
            Lwt.return_unit
          end)
    (fun () -> Lwt_unix.close socket)

let () =
  let address = if Array.length Sys.argv > 1 then Sys.argv.(1) else "127.0.0.1" in
  let port = if Array.length Sys.argv > 2 then int_of_string Sys.argv.(2) else 8123 in
  try Lwt_main.run (run address port)
  with exn ->
    prerr_endline (Printexc.to_string exn);
    exit 1

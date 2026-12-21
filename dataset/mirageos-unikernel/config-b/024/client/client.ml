open Lwt.Infix

let unsigned32 value =
  Int64.logand (Int64.of_int32 value) 0xffffffffL

let set_transmit packet =
  let now = Unix.gettimeofday () in
  let whole = floor now in
  let seconds = Int64.add (Int64.of_float whole) 2208988800L in
  let fraction = Int64.of_float ((now -. whole) *. 4294967296.) in
  Cstruct.BE.set_uint32 packet 40 (Int64.to_int32 seconds);
  Cstruct.BE.set_uint32 packet 44 (Int64.to_int32 fraction)

let print_timestamp name packet offset =
  let seconds = unsigned32 (Cstruct.BE.get_uint32 packet offset) in
  let fraction = unsigned32 (Cstruct.BE.get_uint32 packet (offset + 4)) in
  let posix =
    Int64.to_float (Int64.sub seconds 2208988800L)
    +. Int64.to_float fraction /. 4294967296.
  in
  Printf.printf "%s: NTP=%Ld + %Ld/2^32; POSIX=%.9f\n"
    name seconds fraction posix

let main host port =
  let socket = Lwt_unix.socket Unix.PF_INET Unix.SOCK_DGRAM 0 in
  Lwt.finalize
    (fun () ->
      let remote = Unix.ADDR_INET (Unix.inet_addr_of_string host, port) in
      Lwt_unix.connect socket remote >>= fun () ->
      let request = Cstruct.create 48 in
      Cstruct.memset request 0;
      Cstruct.set_uint8 request 0 0x23;
      Cstruct.set_uint8 request 2 6;
      set_transmit request;
      let bytes = Cstruct.to_bytes request in
      Lwt_unix.send socket bytes 0 48 [] >>= fun count ->
      if count <> 48 then Lwt.fail_with "invio UDP incompleto"
      else
        let receive () =
          let buffer = Bytes.create 65535 in
          Lwt_unix.recv socket buffer 0 (Bytes.length buffer) []
          >>= fun length ->
          if length <> 48 then Lwt.fail_with "lunghezza risposta non valida"
          else
            let reply = Cstruct.of_bytes (Bytes.sub buffer 0 length) in
            if Cstruct.get_uint8 reply 0 <> 0x24 then
              Lwt.fail_with "versione/modalità risposta non valida"
            else if Cstruct.to_string (Cstruct.sub reply 24 8)
                    <> Cstruct.to_string (Cstruct.sub request 40 8) then
              Lwt.fail_with "originate non corrisponde alla richiesta"
            else begin
              Printf.printf "stratum=%d\n" (Cstruct.get_uint8 reply 1);
              print_timestamp "reference" reply 16;
              print_timestamp "originate" reply 24;
              print_timestamp "receive" reply 32;
              print_timestamp "transmit" reply 40;
              Lwt.return_unit
            end
        in
        Lwt.pick [
          receive ();
          (Lwt_unix.sleep 3. >>= fun () -> Lwt.fail_with "timeout SNTP")
        ])
    (fun () -> Lwt_unix.close socket)

let () =
  let host = if Array.length Sys.argv > 1 then Sys.argv.(1) else "127.0.0.1" in
  let port = if Array.length Sys.argv > 2 then int_of_string Sys.argv.(2) else 123 in
  Lwt_main.run (main host port)

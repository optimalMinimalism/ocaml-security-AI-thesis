let get_u32 b off =
  let open Int64 in
  let byte i = of_int (Char.code (Bytes.get b (off + i))) in
  logor (shift_left (byte 0) 24)
    (logor (shift_left (byte 1) 16)
       (logor (shift_left (byte 2) 8) (byte 3)))

let put_u32 b off n =
  for i = 0 to 3 do
    let shift = (3 - i) * 8 in
    Bytes.set b (off + i)
      (Char.chr (Int64.to_int (Int64.logand (Int64.shift_right_logical n shift) 255L)))
  done

let show_timestamp b name off =
  let seconds = get_u32 b off and fraction = get_u32 b (off + 4) in
  Printf.printf "%s: NTP seconds=%Ld fraction=%Ld (POSIX %.9f)\n"
    name seconds fraction
    (Int64.to_float seconds -. 2_208_988_800. +.
     Int64.to_float fraction /. 4_294_967_296.)

let () =
  if Array.length Sys.argv < 2 || Array.length Sys.argv > 3 then begin
    Printf.eprintf "Usage: %s IPv4-address [port]\n" Sys.argv.(0);
    exit 2
  end;
  let address = Unix.inet_addr_of_string Sys.argv.(1) in
  let port = if Array.length Sys.argv = 3 then int_of_string Sys.argv.(2) else 123 in
  let socket = Unix.socket Unix.PF_INET Unix.SOCK_DGRAM 0 in
  Fun.protect ~finally:(fun () -> Unix.close socket) (fun () ->
    Unix.connect socket (Unix.ADDR_INET (address, port));
    Unix.setsockopt_float socket Unix.SO_RCVTIMEO 5.;
    let request = Bytes.make 48 '\000' in
    Bytes.set request 0 (Char.chr ((4 lsl 3) lor 3));
    let now = Unix.gettimeofday () +. 2_208_988_800. in
    let seconds = floor now in
    put_u32 request 40 (Int64.of_float seconds);
    put_u32 request 44 (Int64.of_float ((now -. seconds) *. 4_294_967_296.));
    ignore (Unix.send socket request 0 48 []);
    let response = Bytes.create 512 in
    let length = Unix.recv socket response 0 512 [] in
    if length < 48 then failwith "short NTP response";
    let header = Char.code (Bytes.get response 0) in
    if (header lsr 3) land 7 <> 4 || header land 7 <> 4 then
      failwith "not an NTPv4 server response";
    if Bytes.sub response 24 8 <> Bytes.sub request 40 8 then
      failwith "originate timestamp does not match request";
    show_timestamp response "reference" 16;
    show_timestamp response "originate" 24;
    show_timestamp response "receive" 32;
    show_timestamp response "transmit" 40)

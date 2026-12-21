let set_u32 b off n =
  for i = 0 to 3 do
    let shift = (3 - i) * 8 in
    Bytes.set b (off + i) (Char.chr (Int32.to_int (Int32.logand (Int32.shift_right_logical n shift) 0xffl)))
  done

let get_u32 b off =
  let v = ref 0L in
  for i = 0 to 3 do
    v := Int64.logor (Int64.shift_left !v 8) (Int64.of_int (Char.code (Bytes.get b (off + i))))
  done;
  !v

let show_timestamp b name off =
  Printf.printf "%s: seconds=%Ld fraction=%Ld\n" name (get_u32 b off) (get_u32 b (off + 4))

let () =
  if Array.length Sys.argv < 2 || Array.length Sys.argv > 3 then (
    prerr_endline "Usage: ./client IPv4-address [port]";
    exit 2
  );
  let address = Unix.inet_addr_of_string Sys.argv.(1) in
  let port = if Array.length Sys.argv = 3 then int_of_string Sys.argv.(2) else 123 in
  let socket = Unix.socket Unix.PF_INET Unix.SOCK_DGRAM 0 in
  Fun.protect ~finally:(fun () -> Unix.close socket) (fun () ->
    Unix.connect socket (Unix.ADDR_INET (address, port));
    let request = Bytes.make 48 '\000' in
    Bytes.set request 0 (Char.chr 0x23);
    Bytes.set request 2 (Char.chr 6);
    let now = Unix.gettimeofday () in
    let ntp = now +. 2_208_988_800.0 in
    let seconds = floor ntp in
    let fraction = floor ((ntp -. seconds) *. 4_294_967_296.0) in
    set_u32 request 40 (Int64.to_int32 (Int64.of_float seconds));
    set_u32 request 44 (Int64.to_int32 (Int64.of_float fraction));
    ignore (Unix.send socket request 0 48 []);
    let ready, _, _ = Unix.select [socket] [] [] 5.0 in
    if ready = [] then failwith "SNTP request timed out";
    let reply = Bytes.create 512 in
    let n = Unix.recv socket reply 0 512 [] in
    if n < 48 then failwith "Short SNTP response";
    show_timestamp reply "originate" 24;
    show_timestamp reply "receive" 32;
    show_timestamp reply "transmit" 40)

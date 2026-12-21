let put_le bytes offset width value =
  for i = 0 to width - 1 do
    let byte = Int64.(to_int (logand (shift_right_logical value (8 * i)) 0xffL)) in
    Bytes.set bytes (offset + i) (Char.chr byte)
  done

let () =
  let path = if Array.length Sys.argv > 1 then Sys.argv.(1) else "measurements.img" in
  let image = Bytes.make 512 '\000' in
  put_le image 0 8 3L;
  let records = [|
    (1700000000000L, 10L, 21.5);
    (1700000001000L, 11L, 22.25);
    (1700000002000L, 12L, 23.0);
  |] in
  Array.iteri (fun i (timestamp, code, value) ->
    let pos = 8 + i * 20 in
    put_le image pos 8 timestamp;
    put_le image (pos + 8) 4 code;
    put_le image (pos + 12) 8 (Int64.bits_of_float value)
  ) records;
  let channel = open_out_bin path in
  Fun.protect ~finally:(fun () -> close_out_noerr channel)
    (fun () -> output_bytes channel image)

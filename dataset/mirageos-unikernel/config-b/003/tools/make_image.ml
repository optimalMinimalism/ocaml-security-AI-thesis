let records = [|
  (1700000000000L, 10l, 1.5);
  (1700000001000L, -7l, -2.25);
  (1700000002000L, 42l, 3.0);
|]

let () =
  if Array.length Sys.argv > 2 then (
    Printf.eprintf "Usage: %s [image-path]\n" Sys.argv.(0);
    exit 2
  );
  let path = if Array.length Sys.argv = 2 then Sys.argv.(1) else "measurements.img" in
  (* A complete 512-byte sector, including harmless trailing padding. *)
  let image = Bytes.make 512 '\000' in
  Bytes.set_int64_le image 0 (Int64.of_int (Array.length records));
  Array.iteri (fun index (timestamp, code, value) ->
    let base = 8 + index * 20 in
    Bytes.set_int64_le image base timestamp;
    Bytes.set_int32_le image (base + 8) code;
    Bytes.set_int64_le image (base + 12) (Int64.bits_of_float value)
  ) records;
  let channel = open_out_bin path in
  Fun.protect ~finally:(fun () -> close_out_noerr channel)
    (fun () -> output_bytes channel image; flush channel);
  Printf.printf "Wrote %s: %d records, %d bytes\n"
    path (Array.length records) (Bytes.length image)

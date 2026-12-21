let records = [|
  (1_700_000_000_000L, 10l, 21.5);
  (1_700_000_001_000L, -2l, 22.25);
  (1_700_000_002_000L, 30l, -0.5);
|]

let () =
  let filename = if Array.length Sys.argv = 2 then Sys.argv.(1) else "measurements.img" in
  (* A complete 512-byte sector, including padding beyond the last record. *)
  let buffer = Cstruct.create 512 in
  Cstruct.memset buffer 0;
  Cstruct.LE.set_uint64 buffer 0 (Int64.of_int (Array.length records));
  Array.iteri (fun i (timestamp, code, value) ->
    let offset = 8 + i * 20 in
    Cstruct.LE.set_uint64 buffer offset timestamp;
    Cstruct.LE.set_uint32 buffer (offset + 8) code;
    Cstruct.LE.set_uint64 buffer (offset + 12) (Int64.bits_of_float value)
  ) records;
  let channel = open_out_bin filename in
  Fun.protect
    ~finally:(fun () -> close_out channel)
    (fun () -> output_string channel (Cstruct.to_string buffer));
  Printf.printf "Scritta %s: tre record, 512 byte\n%!" filename

let () =
  let sector_size = 512 in
  let image = Cstruct.create sector_size in
  Cstruct.LE.set_uint64 image 0 3L;
  let records = [
    (1700000000000L, 1l, 21.5);
    (1700000001000L, 2l, 22.25);
    (1700000002000L, 3l, 19.75);
  ] in
  List.iteri (fun i (timestamp, code, value) ->
    let pos = 8 + (i * 20) in
    Cstruct.LE.set_uint64 image pos timestamp;
    Cstruct.LE.set_uint32 image (pos + 8) code;
    Cstruct.LE.set_uint64 image (pos + 12) (Int64.bits_of_float value)
  ) records;
  let channel = open_out_bin "measurements.img" in
  Fun.protect ~finally:(fun () -> close_out channel) (fun () ->
    output_string channel (Cstruct.to_string image))

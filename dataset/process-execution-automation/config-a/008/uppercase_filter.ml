let () =
  try
    let buffer = Bytes.create 65536 in
    let rec loop () =
      let count = input stdin buffer 0 (Bytes.length buffer) in
      if count > 0 then (
        for i = 0 to count - 1 do
          Bytes.set buffer i (Char.uppercase_ascii (Bytes.get buffer i))
        done;
        output stdout buffer 0 count;
        loop ())
    in
    loop ();
    flush stdout
  with exn ->
    prerr_endline (Printexc.to_string exn);
    exit 1

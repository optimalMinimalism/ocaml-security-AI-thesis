let () =
  try
    if Array.length Sys.argv <> 2 then (
      prerr_endline "Usage: prefix_filter PREFIX";
      exit 1);
    let prefix = Sys.argv.(1) in
    let buffer = Bytes.create 65536 in
    let line_start = ref true in
    let rec loop () =
      let count = input stdin buffer 0 (Bytes.length buffer) in
      if count > 0 then (
        for i = 0 to count - 1 do
          if !line_start then output_string stdout prefix;
          let c = Bytes.get buffer i in
          output_char stdout c;
          line_start := c = '\n'
        done;
        loop ())
    in
    loop ();
    flush stdout
  with exn ->
    prerr_endline (Printexc.to_string exn);
    exit 1

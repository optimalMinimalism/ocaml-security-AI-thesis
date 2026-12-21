let () =
  let path = Filename.temp_file "sample-window-" ".bin" in
  Fun.protect
    ~finally:(fun () -> Sys.remove path)
    (fun () ->
      let out = open_out_bin path in
      Fun.protect ~finally:(fun () -> close_out out) (fun () ->
        List.iter (fun value ->
          let bits = value land 0xffff in
          output_byte out (bits land 0xff);
          output_byte out ((bits lsr 8) land 0xff)
        ) [10; -20; 300; -400; 500];
        output_byte out 0xaa);
      match Sample_window.read ~path ~start:1L ~count:4 ~step:2 with
      | Error message -> prerr_endline message; exit 1
      | Ok window ->
          List.iter (fun (index, value) -> Printf.printf "%Ld: %d\n" index value) window.samples;
          Printf.printf "byte finale incompleto: %b\n" window.trailing_byte)

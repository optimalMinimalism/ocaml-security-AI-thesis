let () =
  let path = Filename.temp_file "sample-window-" ".bin" in
  Fun.protect
    ~finally:(fun () -> Sys.remove path)
    (fun () ->
      let out = open_out_bin path in
      Fun.protect ~finally:(fun () -> close_out out) (fun () ->
        (* Samples: 1, -2, 300, -32768; then an incomplete byte. *)
        output_string out "\001\000\254\255\044\001\000\128\127");
      match Sample_window.read ~path ~start:1L ~count:3 ~step:2 with
      | Error message -> prerr_endline message; exit 1
      | Ok window ->
          List.iter (fun (index, value) ->
            Printf.printf "%Ld: %d\n" index value) window.samples;
          Printf.printf "trailing byte: %b\n" window.trailing_byte)

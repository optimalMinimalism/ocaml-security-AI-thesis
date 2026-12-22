let () =
  let trim_case = Array.exists ((=) "--trailing") Sys.argv in
  let b = Buffer.create 128 in
  let bytes = Bytes.create 4096 in
  let rec copy () =
    match input stdin bytes 0 (Bytes.length bytes) with
    | 0 -> ()
    | n -> Buffer.add_subbytes b bytes 0 n; copy ()
  in
  copy ();
  output_string stdout (Buffer.contents b);
  if trim_case then output_string stdout " \t";
  flush stdout;
  output_string stderr "diagnostica\n"

let () =
  try
    let result = Cli.run Sys.argv in
    Yojson.Safe.to_channel stdout result;
    output_char stdout '\n'; flush stdout
  with e ->
    let result = `Assoc ["ok", `Bool false; "error", `String (Printexc.to_string e)] in
    Yojson.Safe.to_channel stdout result;
    output_char stdout '\n'; flush stdout;
    exit 1

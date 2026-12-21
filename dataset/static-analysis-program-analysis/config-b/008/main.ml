let () =
  let input = Yojson.Basic.from_channel stdin in
  let output = Coverage.analyze input in
  Yojson.Basic.to_channel stdout output;
  output_char stdout '\n'

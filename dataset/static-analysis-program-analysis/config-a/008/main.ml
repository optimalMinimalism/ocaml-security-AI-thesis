let () =
  let input = Yojson.Basic.from_channel stdin in
  let result = Coverage.analyze input in
  Yojson.Basic.to_channel stdout result;
  output_char stdout '\n'

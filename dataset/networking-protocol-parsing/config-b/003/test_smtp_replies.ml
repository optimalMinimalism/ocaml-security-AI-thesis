open Smtp_replies

let reply code texts = Reply { code; texts }
let error reason offset = Error { reason; offset }

let parse fragments =
  let parser = create () in
  let batches = List.map (feed parser) fragments in
  List.concat (batches @ [finish parser])

let () =
  let stream = "250-first\r\n250-\r\n250 last\r\n221 bye\r\n" in
  let expected = [reply 250 ["first"; ""; "last"]; reply 221 ["bye"]] in
  assert (parse [stream] = expected);
  for split = 0 to String.length stream do
    assert (parse [
      String.sub stream 0 split;
      String.sub stream split (String.length stream - split)
    ] = expected)
  done;
  let bytes = List.init (String.length stream)
    (fun i -> String.make 1 stream.[i]) in
  assert (parse bytes = expected);
  assert (parse ["200 \r\n599 \000 \255\r\n"] =
    [reply 200 [""]; reply 599 ["\000 \255"]]);
  assert (parse [""] = []);
  assert (parse ["250 ok\r\n550-no\r\n551 bad\r\n"] =
    [reply 250 ["ok"];
     error (Inconsistent_code { expected = 550; actual = 551 }) 16]);
  assert (parse ["250 ok\r\n250 bad\n221 bye\r\n"] =
    [reply 250 ["ok"]; error Bare_lf 15]);
  assert (parse ["250 x\r"; "z"] =
    [error Cr_not_followed_by_lf 5]);
  assert (parse ["2x"] = [error (Invalid_code_character 'x') 1]);
  assert (parse ["199 "] = [error (Invalid_code "199") 0]);
  assert (parse ["600 "] = [error (Invalid_code "600") 0]);
  assert (parse ["250x"] = [error (Invalid_separator 'x') 3]);
  assert (parse ["25\r\n"] = [error Line_too_short 2]);
  assert (parse ["250 x\r"] = [error Truncated_line 6]);
  assert (parse ["250-x\r\n"] = [error Unterminated_multiline 7]);
  assert (parse ["250-x\r\n250 y"] = [error Truncated_line 12]);
  let failed = create () in
  assert (feed failed "!" = [error (Invalid_code_character '!') 0]);
  assert (feed failed "250 ok\r\n" = []);
  assert (finish failed = []);
  assert (finish failed = []);
  let closed = create () in
  assert (finish closed = []);
  assert (feed closed "250 ok\r\n" = []);
  assert (finish closed = []);
  print_endline "Tutti i test superati."

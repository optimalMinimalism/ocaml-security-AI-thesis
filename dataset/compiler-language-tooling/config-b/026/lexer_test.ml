open Lexer

let check source expected =
  let tokens, diagnostic = lex source in
  assert (diagnostic = None);
  assert (List.map (fun t -> t.kind) tokens = expected);
  List.iter (fun t ->
    assert (0 <= t.start_offset);
    assert (t.start_offset <= t.end_offset);
    assert (t.end_offset <= String.length source)
  ) tokens

let error source offset expected =
  let tokens, diagnostic = lex source in
  assert (List.map (fun t -> t.kind) tokens = expected);
  match diagnostic with
  | Some d -> assert (d.offset = offset)
  | None -> failwith "Diagnostica attesa"

let () =
  check "" [EOF];
  check "a_9 001 + - * / ( ) { } , ;\t\r\n"
    [IDENT "a_9"; INT "001"; PLUS; MINUS; STAR; SLASH;
     LPAREN; RPAREN; LBRACE; RBRACE; COMMA; SEMICOLON; EOF];
  check {|""|} [STRING_START; STRING_END; EOF];
  check {|"a\n\t\"\\\${x}"|}
    [STRING_START; TEXT "a\n\t\"\\${x}"; STRING_END; EOF];
  check {|"${{x}}"|}
    [STRING_START; INTERP_START; LBRACE; IDENT "x"; RBRACE;
     INTERP_END; STRING_END; EOF];
  check {|"a${"b${x}"}c"|}
    [STRING_START; TEXT "a"; INTERP_START; STRING_START;
     TEXT "b"; INTERP_START; IDENT "x"; INTERP_END;
     STRING_END; INTERP_END; TEXT "c"; STRING_END; EOF];
  let tokens, diagnostic = lex {|"a\nb"|} in
  assert (diagnostic = None);
  begin match tokens with
  | [_; {kind = TEXT "a\nb"; start_offset = 1; end_offset = 5}; _; _] -> ()
  | _ -> failwith "Intervallo TEXT errato"
  end;
  error "a @" 2 [IDENT "a"];
  error {|"ab\q"|} 3 [STRING_START; TEXT "ab"];
  error {|"ab|} 0 [STRING_START; TEXT "ab"];
  error {|"${x|} 1 [STRING_START; INTERP_START; IDENT "x"];
  error {|"${"x|} 3
    [STRING_START; INTERP_START; STRING_START; TEXT "x"];
  print_endline "Test superati."

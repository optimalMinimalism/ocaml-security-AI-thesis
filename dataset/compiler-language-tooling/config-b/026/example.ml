let show_kind = function
  | Lexer.IDENT s -> Printf.sprintf "IDENT(%S)" s
  | Lexer.INT s -> Printf.sprintf "INT(%s)" s
  | Lexer.TEXT s -> Printf.sprintf "TEXT(%S)" s
  | Lexer.PLUS -> "PLUS" | Lexer.MINUS -> "MINUS"
  | Lexer.STAR -> "STAR" | Lexer.SLASH -> "SLASH"
  | Lexer.LPAREN -> "LPAREN" | Lexer.RPAREN -> "RPAREN"
  | Lexer.LBRACE -> "LBRACE" | Lexer.RBRACE -> "RBRACE"
  | Lexer.COMMA -> "COMMA" | Lexer.SEMICOLON -> "SEMICOLON"
  | Lexer.STRING_START -> "STRING_START"
  | Lexer.STRING_END -> "STRING_END"
  | Lexer.INTERP_START -> "INTERP_START"
  | Lexer.INTERP_END -> "INTERP_END"
  | Lexer.EOF -> "EOF"

let () =
  let source = {|"ciao ${f("interno ${x}", {1 + 2})}!"|} in
  Printf.printf "Sorgente: %s\n" source;
  let tokens, diagnostic = Lexer.lex source in
  List.iter (fun (t : Lexer.token) ->
    Printf.printf "[%d,%d) %s\n"
      t.start_offset t.end_offset (show_kind t.kind)
  ) tokens;
  match diagnostic with
  | None -> ()
  | Some d ->
      Printf.eprintf "Errore al byte %d: %s\n" d.offset d.reason;
      exit 1

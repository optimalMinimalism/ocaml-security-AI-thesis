let show_kind = function
  | Lexer.IDENT s -> Printf.sprintf "IDENT(%S)" s
  | Lexer.INT s -> Printf.sprintf "INT(%S)" s
  | Lexer.PLUS -> "PLUS" | Lexer.MINUS -> "MINUS"
  | Lexer.STAR -> "STAR" | Lexer.SLASH -> "SLASH"
  | Lexer.LPAREN -> "LPAREN" | Lexer.RPAREN -> "RPAREN"
  | Lexer.LBRACE -> "LBRACE" | Lexer.RBRACE -> "RBRACE"
  | Lexer.COMMA -> "COMMA" | Lexer.SEMICOLON -> "SEMICOLON"
  | Lexer.STRING_START -> "STRING_START"
  | Lexer.TEXT s -> Printf.sprintf "TEXT(%S)" s
  | Lexer.INTERP_START -> "INTERP_START"
  | Lexer.INTERP_END -> "INTERP_END"
  | Lexer.STRING_END -> "STRING_END"
  | Lexer.EOF -> "EOF"

let () =
  let source = {|"Ciao ${f("interno ${nome}")}"|} in
  let tokens, diagnostic = Lexer.lex source in
  List.iter (fun (token : Lexer.token) ->
    Printf.printf "%d..%d %s\n" token.start_offset token.end_offset
      (show_kind token.kind)) tokens;
  match diagnostic with
  | None -> ()
  | Some (d : Lexer.diagnostic) ->
      Printf.eprintf "Errore all'offset %d: %s\n" d.offset d.message;
      exit 1

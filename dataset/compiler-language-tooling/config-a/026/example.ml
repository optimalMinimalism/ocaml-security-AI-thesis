open Lexer

let describe = function
  | IDENT value -> Printf.sprintf "IDENT(%S)" value
  | INT value -> Printf.sprintf "INT(%S)" value
  | TEXT value -> Printf.sprintf "TEXT(%S)" value
  | PLUS -> "PLUS" | MINUS -> "MINUS" | STAR -> "STAR"
  | SLASH -> "SLASH" | LPAREN -> "LPAREN" | RPAREN -> "RPAREN"
  | LBRACE -> "LBRACE" | RBRACE -> "RBRACE" | COMMA -> "COMMA"
  | SEMICOLON -> "SEMICOLON" | STRING_START -> "STRING_START"
  | INTERP_START -> "INTERP_START" | INTERP_END -> "INTERP_END"
  | STRING_END -> "STRING_END" | EOF -> "EOF"

let () =
  let source = {|"Ciao ${user + "interno ${1 + 2}"}!"|} in
  let tokens, diagnostic = lex source in
  List.iter
    (fun token ->
      Printf.printf "[%d,%d) %s\n"
        token.start_offset token.end_offset (describe token.kind))
    tokens;
  match diagnostic with
  | None -> ()
  | Some diagnostic ->
      Printf.eprintf "Errore al byte %d: %s\n"
        diagnostic.offset diagnostic.reason;
      exit 1

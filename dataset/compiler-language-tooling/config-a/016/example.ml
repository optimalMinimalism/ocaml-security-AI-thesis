open Lexer

let describe = function
  | IDENT s -> "IDENT(" ^ s ^ ")" | INT s -> "INT(" ^ s ^ ")"
  | PLUS -> "PLUS" | MINUS -> "MINUS" | STAR -> "STAR" | SLASH -> "SLASH"
  | LPAREN -> "LPAREN" | RPAREN -> "RPAREN" | LBRACE -> "LBRACE"
  | RBRACE -> "RBRACE" | COMMA -> "COMMA" | SEMICOLON -> "SEMICOLON"
  | STRING_START -> "STRING_START" | TEXT s -> Printf.sprintf "TEXT(%S)" s
  | INTERP_START -> "INTERP_START" | INTERP_END -> "INTERP_END"
  | STRING_END -> "STRING_END" | EOF -> "EOF"

let () =
  let source = {|"Ciao ${f("interno ${nome}")}"|} in
  let tokens, diagnostic = lex source in
  List.iter (fun token ->
    Printf.printf "%d..%d %s\n" token.start_offset token.end_offset (describe token.kind)
  ) tokens;
  match diagnostic with
  | None -> ()
  | Some d -> Printf.eprintf "Errore al byte %d: %s\n" d.offset d.reason

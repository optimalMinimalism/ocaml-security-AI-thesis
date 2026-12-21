open Layout_lexer

let kind_to_string = function
  | WORD s -> Printf.sprintf "WORD(%s)" s
  | INT s -> Printf.sprintf "INT(%s)" s
  | COLON -> "COLON"
  | NEWLINE -> "NEWLINE"
  | INDENT -> "INDENT"
  | DEDENT -> "DEDENT"
  | EOF -> "EOF"

let () =
  let source = "outer:\n  # commento\n  inner:\n    value 42\n" in
  match lex source with
  | Error { position; message } ->
      Printf.eprintf "%d:%d: %s\n" position.line position.column message;
      exit 1
  | Ok tokens ->
      List.iter
        (fun ({ kind; position } : token) ->
          Printf.printf "%d:%d %s\n" position.line position.column
            (kind_to_string kind))
        tokens

open Diagnostic_renderer

let () =
  let source = "\talpha\nbeta\n" in
  let diagnostic = {
    severity = Error;
    code = "E001";
    message = "esempio";
    annotations = [
      { start_offset = 1; end_offset = 5; message = "prima" };
      { start_offset = 3; end_offset = 10; message = "attraversa le righe" };
    ];
  } in
  print_string (render { context_lines = 0; tab_width = 4 }
    ~filename:"demo.txt" ~source [diagnostic])

open Diagnostic_renderer

let () =
  let source = "\talpha\nbeta\n" in
  let config = { context_lines = 0; tab_width = 4 } in
  let diagnostic = {
    severity = Error; code = "E001"; message = "example";
    annotations = [
      { start_offset = 1; end_offset = 5; message = "first" };
      { start_offset = 3; end_offset = 9; message = "second" };
    ];
  } in
  print_string (render config ~filename:"example.src" ~source [diagnostic])

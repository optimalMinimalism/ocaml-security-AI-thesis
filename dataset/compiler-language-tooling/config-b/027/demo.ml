open Diagnostic_renderer

let () =
  let source = "\tlet x = 1\n\tlet y = x + 2\nprint y\n" in
  let config = { context_lines = 0; tab_width = 4 } in
  let diagnostics = [
    {
      severity = Error;
      code = "E001";
      message = "esempio";
      annotations = [
        { start_offset = 5; end_offset = 6; message = "A" };
        { start_offset = 5; end_offset = 10; message = "B" };
        { start_offset = 9; end_offset = 25; message = "M" };
      ];
    };
  ] in
  print_string (render config ~filename:"demo.ml" ~source diagnostics);
  (* Consultazione delle posizioni, senza modificare l'output dimostrativo. *)
  match locate_annotations config ~source diagnostics with
  | [first :: second :: third :: []] ->
      assert (first.location.start_pos = { line = 1; column = 9 });
      assert (first.location.end_pos = { line = 1; column = 10 });
      assert (second.location.end_pos = { line = 1; column = 14 });
      assert (third.location.start_pos = { line = 1; column = 13 });
      assert (third.location.end_pos = { line = 2; column = 18 })
  | _ -> assert false

open Diagnostic_renderer

let () =
  let config = { context_lines = 0; tab_width = 4 } in
  let source = "\tlet x = 1\r\n\tuse x\n" in
  let diagnostics = [
    { severity = Error;
      code = "E001";
      message = "esempio";
      annotations = [
        { start_offset = 1; end_offset = 6; message = "nome" };
        { start_offset = 5; end_offset = 10; message = "valore" };
        { start_offset = 7; end_offset = 18; message = "flusso" };
      ] }
  ] in
  print_string (render config ~file_name:"demo.ml" ~source diagnostics);
  (* Consultabile separatamente, senza modificare il testo stampato. *)
  let positions = locate_annotations config ~source diagnostics in
  match positions with
  | (first :: _) :: _ ->
      assert (first.start_pos = { line = 1; column = 5 });
      assert (first.end_pos = { line = 1; column = 10 })
  | _ -> assert false

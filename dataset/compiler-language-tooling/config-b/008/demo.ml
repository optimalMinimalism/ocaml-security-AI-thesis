let () =
  (* PUSH 42; JMP -6, relativo all'offset 6. *)
  let program = Bytes.of_string "\x01\x2A\x00\x10\xFA\xFF" in
  match Disassembler.disassemble program with
  | Ok listing -> print_endline listing
  | Error { offset; message } ->
      Printf.eprintf "Errore all'offset %04X: %s\n" offset message;
      exit 1

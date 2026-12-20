let () =
  (* PUSH 3; JMP -6; HALT. Il salto parte dall'offset 6 e arriva a 0. *)
  let program = Bytes.of_string "\x01\x03\x00\x10\xFA\xFF\xFF" in
  match Disassembler.disassemble program with
  | Ok listing -> print_string listing
  | Error error ->
      Printf.eprintf "Errore a offset %04X: %s\n"
        error.offset error.message;
      exit 1

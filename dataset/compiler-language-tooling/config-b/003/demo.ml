let () =
  (* PUSH 42; JZ -6; HALT. Il salto parte da 6 e arriva a 0. *)
  let program = Bytes.of_string "\x01\x2A\x00\x11\xFA\xFF\xFF" in
  match Disassembler.disassemble program with
  | Ok listing -> print_string listing
  | Error error ->
      Printf.eprintf "Errore a %04X: %s\n" error.offset error.message;
      exit 1

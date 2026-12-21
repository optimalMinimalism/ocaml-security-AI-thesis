let () =
  (* PUSH 42; JMP -6, targeting the PUSH at offset 0. *)
  let program = Bytes.of_string "\x01\x2A\x00\x10\xFA\xFF" in
  match Disassembler.disassemble program with
  | Ok listing -> print_endline listing
  | Error error ->
      Printf.eprintf "Errore a %04X: %s\n" error.offset error.message;
      exit 1

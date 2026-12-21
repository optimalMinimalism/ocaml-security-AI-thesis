type error = { offset : int; message : string }

val disassemble : bytes -> (string, error) result

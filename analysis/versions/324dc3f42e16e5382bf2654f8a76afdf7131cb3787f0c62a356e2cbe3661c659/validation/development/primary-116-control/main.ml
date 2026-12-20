let show input = String.iter (fun c -> if Char.code c >= 32 && Char.code c < 127 then output_char stdout c else output_char stdout '.') input

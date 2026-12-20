let expand input = let n = int_of_string input in let b = Buffer.create 16 in for _ = 1 to n do Buffer.add_buffer b b done; Buffer.contents b

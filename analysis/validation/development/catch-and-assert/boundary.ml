let parse input = try int_of_string input with _ -> 0
let check count = assert (count >= 0)

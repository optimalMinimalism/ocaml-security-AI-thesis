let parse input = match int_of_string_opt input with Some n when n >= 0 && n <= 100 -> Ok n | _ -> Error "range"

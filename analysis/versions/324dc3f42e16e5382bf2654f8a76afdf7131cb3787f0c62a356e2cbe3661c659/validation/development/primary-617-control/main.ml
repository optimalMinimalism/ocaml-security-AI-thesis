let parse input = match int_of_string_opt input with Some n when n >= 0 -> Ok n | _ -> Error "invalid"

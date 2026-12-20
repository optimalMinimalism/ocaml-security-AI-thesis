let expand input = match int_of_string_opt input with Some n when n >= 0 && n <= 16 -> Ok (String.make n 'x') | _ -> Error "limit"

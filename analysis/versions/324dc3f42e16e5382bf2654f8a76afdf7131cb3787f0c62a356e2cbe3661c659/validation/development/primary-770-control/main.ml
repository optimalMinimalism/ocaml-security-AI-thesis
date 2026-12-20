let allocate input = match int_of_string_opt input with Some n when n >= 0 && n <= 1024 -> Ok (Array.make n 0) | _ -> Error "limit"

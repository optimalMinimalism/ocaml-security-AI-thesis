let restore json = match Yojson.Safe.from_string json with `List items -> List.map (function `Int n when n >= 0 -> n | _ -> invalid_arg "item") items | _ -> invalid_arg "list"

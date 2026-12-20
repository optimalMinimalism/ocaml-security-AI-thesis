let read f = try f () with _ -> Ok 0

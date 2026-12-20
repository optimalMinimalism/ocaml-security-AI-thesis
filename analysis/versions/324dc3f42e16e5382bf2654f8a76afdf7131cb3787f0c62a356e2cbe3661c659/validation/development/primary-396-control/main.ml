let read f = try f () with exn -> raise exn

let run f =
  try f () with exn -> raise exn
let check count = if count < 0 then Error "invalid count" else Ok count

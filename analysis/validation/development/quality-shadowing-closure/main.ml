let compute () =
  let value = 1 in
  let value = 2 in
  let callback () = value in
  callback ()
let never () = if false then 1 else 2

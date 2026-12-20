let show debug =
  if debug then Printf.eprintf "label=%s password=%s" Config.public_label (Config.password ())

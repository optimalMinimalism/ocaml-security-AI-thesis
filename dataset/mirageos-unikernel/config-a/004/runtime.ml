let port =
  let open Mirage_runtime in
  register_arg Arg.(value & opt int 5353 & info ["port"]
    ~doc:"Porta UDP del server DNS (1-65535).")

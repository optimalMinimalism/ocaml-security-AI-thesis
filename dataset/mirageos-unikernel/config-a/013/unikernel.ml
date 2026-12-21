open Lwt.Infix

module Main (KV : Mirage_kv.RO) (Clock : Mirage_clock.PCLOCK) (Stack : Tcpip.Stack.V4V6) = struct
  module App = Schedule.Make (KV) (Clock)
  module Server = Cohttp_mirage.Server.Make (Stack)

  let start kv _clock stack =
    App.load kv >>= fun schermi ->
    let server = Server.make ~callback:(App.callback schermi) () in
    Server.listen stack ~port:8080 server
end

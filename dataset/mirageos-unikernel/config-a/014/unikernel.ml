open Lwt.Infix

module Main (Stack : Mirage_stack.V4) (Clock : Mirage_clock.PCLOCK) = struct
  module Server = Sntp.Make (Stack) (Clock)

  let start stack clock =
    let cfg = Sntp.config ~port:123 ~stratum:2 ~precision:(-20) ~reference_id:"LOCL" () in
    let server = Server.start ~stack ~clock cfg in
    let rec report () =
      Lwt_unix.sleep 60.0 >>= fun () ->
      let s = Server.stats server in
      Logs.info (fun m -> m "SNTP received=%Ld sent=%Ld ignored=%Ld" s.received s.sent s.ignored);
      report ()
    in
    Lwt.join [Stack.listen stack; report ()]
end

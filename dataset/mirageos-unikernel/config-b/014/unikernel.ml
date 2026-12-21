module Main (Stack : Mirage_stack.V4) (Clock : Mirage_clock.PCLOCK) = struct
  module Server = Sntp.Make (Stack) (Clock)

  let start stack _clock =
    let config = {
      Sntp.port = 123;
      stratum = 1;
      precision = -20;
      reference_id = "LOCL";
    } in
    let server = Server.start ~config stack in
    let _snapshot = Server.stats server in
    Stack.listen stack
end

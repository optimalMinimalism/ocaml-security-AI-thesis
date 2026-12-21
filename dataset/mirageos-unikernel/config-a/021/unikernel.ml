module Make (Stack : Mirage_stack.V4V6) = struct
  module Sessions = Session.Make (Stack.TCP)

  let start stack =
    let world = World.configured in
    World.validate world;
    let port = Key_gen.port () in
    if port < 1 || port > 65535 then
      invalid_arg "La porta TCP deve essere compresa tra 1 e 65535";
    Stack.TCP.listen (Stack.tcp stack) ~port (Sessions.run world);
    Stack.listen stack
end

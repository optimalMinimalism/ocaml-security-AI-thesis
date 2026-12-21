open Lwt.Infix

module Make (Stack : Mirage_stack.V4V6) = struct
  module TCP = Stack.TCP

  let write flow text =
    TCP.write flow (Cstruct.of_string (text ^ "\n")) >|= function
    | Ok () -> true
    | Error _ -> false

  let serve flow =
    let session = Engine.create World.value in
    let pending = Buffer.create 256 in
    let rec process text offset =
      match String.index_from_opt text offset '\n' with
      | None ->
          Buffer.add_substring pending text offset (String.length text - offset);
          Lwt.return_true
      | Some finish ->
          Buffer.add_substring pending text offset (finish - offset);
          let line = Buffer.contents pending in
          Buffer.clear pending;
          match Engine.handle session line with
          | Engine.Close response -> write flow response >|= fun _ -> false
          | Engine.Reply response ->
              write flow response >>= fun ok ->
              if ok then process text (finish + 1) else Lwt.return_false
    in
    let rec read () =
      TCP.read flow >>= function
      | Error _ | Ok `Eof -> Lwt.return_unit
      | Ok (`Data data) ->
          process (Cstruct.to_string data) 0 >>= fun continue ->
          if continue then read () else Lwt.return_unit
    in
    Lwt.finalize
      (fun () -> write flow (Engine.look session) >>= fun ok ->
        if ok then read () else Lwt.return_unit)
      (fun () -> TCP.close flow)

  let start stack =
    World.validate World.value;
    let port = Key_gen.port () in
    if port < 1 || port > 65535 then invalid_arg "Porta TCP non valida";
    TCP.listen (Stack.tcp stack) ~port (fun flow ->
      Lwt.catch (fun () -> serve flow) (fun _ -> Lwt.return_unit));
    Stack.listen stack
end

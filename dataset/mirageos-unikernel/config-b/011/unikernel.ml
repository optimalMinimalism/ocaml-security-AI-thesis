open Lwt.Infix

module Make (Stack : Mirage_stack.V4V6) = struct
  module TCP = Stack.TCP

  let send flow text =
    TCP.write flow (Cstruct.of_string (text ^ "\n")) >|= function
    | Ok () -> true
    | Error _ -> false

  let serve flow =
    let session = Session.create () in
    let pending = Buffer.create 256 in
    let max_line = 65536 in
    let rec consume data pos =
      if pos = String.length data then Lwt.return_true
      else
        match String.index_from_opt data pos '\n' with
        | None ->
            let length = String.length data - pos in
            if Buffer.length pending + length > max_line then
              send flow "Comando troppo lungo." >|= fun _ -> false
            else begin
              Buffer.add_substring pending data pos length;
              Lwt.return_true
            end
        | Some last ->
            let length = last - pos in
            if Buffer.length pending + length > max_line then
              send flow "Comando troppo lungo." >|= fun _ -> false
            else begin
              Buffer.add_substring pending data pos length;
              let line = Buffer.contents pending in
              Buffer.clear pending;
              match Session.execute session line with
              | Session.Quit message -> send flow message >|= fun _ -> false
              | Session.Reply message ->
                  send flow message >>= fun ok ->
                  if ok then consume data (last + 1) else Lwt.return_false
            end
    in
    let rec read () =
      TCP.read flow >>= function
      | Error _ | Ok `Eof -> Lwt.return_unit
      | Ok (`Data data) ->
          consume (Cstruct.to_string data) 0 >>= fun continue ->
          if continue then read () else Lwt.return_unit
    in
    Lwt.finalize
      (fun () ->
        Lwt.catch
          (fun () ->
            send flow (Session.describe session) >>= fun ok ->
            if ok then read () else Lwt.return_unit)
          (fun _ -> Lwt.return_unit))
      (fun () -> TCP.close flow)

  let start stack =
    World.validate ();
    TCP.listen (Stack.tcp stack) ~port:World.port serve;
    Stack.listen stack
end

open Lwt.Infix

(* Il trasporto usa soltanto l'interfaccia Mirage_flow.S. *)
module Connection (Flow : Mirage_flow.S) = struct
  exception Disconnected

  let send flow lines =
    let data = Cstruct.of_string (String.concat "\n" lines ^ "\n") in
    Flow.write flow data >>= function
    | Ok () -> Lwt.return_unit
    | Error _ -> Lwt.fail Disconnected

  let run world flow =
    let session = Engine.create world in
    let pending = Buffer.create 128 in
    let overflow = ref false in
    let dispatch () =
      if !overflow then begin
        overflow := false;
        Buffer.clear pending;
        send flow ["Commande troppo lungo: limite " ^
                   string_of_int World.max_command_bytes ^ " byte."]
        >|= fun () -> true
      end else begin
        let text = Buffer.contents pending in
        Buffer.clear pending;
        let length = String.length text in
        let text =
          if length > 0 && text.[length - 1] = '\r' then
            String.sub text 0 (length - 1)
          else text
        in
        let response = Engine.execute session text in
        send flow response.lines >|= fun () -> not response.quit
      end
    in
    let rec consume data index =
      if index = Cstruct.length data then Lwt.return_true
      else
        let character = Cstruct.get_char data index in
        if character = '\n' then
          dispatch () >>= fun continue ->
          if continue then consume data (index + 1) else Lwt.return_false
        else begin
          if not !overflow then begin
            if Buffer.length pending >= World.max_command_bytes then begin
              overflow := true;
              Buffer.clear pending
            end else Buffer.add_char pending character
          end;
          consume data (index + 1)
        end
    in
    let rec read () =
      Flow.read flow >>= function
      | Error _ | Ok `Eof -> Lwt.return_unit
      | Ok (`Data data) ->
          consume data 0 >>= fun continue ->
          if continue then read () else Lwt.return_unit
    in
    Lwt.finalize
      (fun () ->
        Lwt.catch
          (fun () ->
            send flow ("Benvenuto! Digita GUARDA, VAI, PRENDI, INVENTARIO o ESCI."
                       :: Engine.look session) >>= read)
          (function Disconnected -> Lwt.return_unit | exn -> Lwt.fail exn))
      (fun () -> Lwt.catch (fun () -> Flow.close flow) (fun _ -> Lwt.return_unit))
end

module Make (Stack : Mirage_stack.V4V6) = struct
  module Client = Connection (Stack.TCP)

  let start stack =
    if World.port < 1 || World.port > 65535 then invalid_arg "Porta TCP non valida";
    if World.max_command_bytes < 1 then invalid_arg "Limite comandi non valido";
    let world = Engine.configure World.configuration in
    Stack.listen_tcp stack ~port:World.port (fun flow ->
      (* Un guasto di una connessione non deve arrestare lo stack. *)
      Lwt.catch (fun () -> Client.run world flow) (fun _ -> Lwt.return_unit));
    Stack.listen stack
end

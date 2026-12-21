open Lwt.Infix

module Make (Flow : Mirage_flow.S) = struct
  exception Write_failed

  let max_line_bytes = 65536

  let send flow text =
    Flow.write flow (Cstruct.of_string (text ^ "\n")) >>= function
    | Ok () -> Lwt.return_unit
    | Error _ -> Lwt.fail Write_failed

  let run world flow =
    let session = Engine.create world in
    let pending = Buffer.create 128 in
    let handle_line () =
      let line = Buffer.contents pending in
      Buffer.clear pending;
      (* Accept both LF and CRLF, including CRLF split across reads. *)
      let length = String.length line in
      let line =
        if length > 0 && line.[length - 1] = '\r' then
          String.sub line 0 (length - 1)
        else line
      in
      let reply = Engine.execute session line in
      send flow reply.text >|= fun () -> not reply.quit
    in
    let rec consume data index =
      if index = Cstruct.length data then Lwt.return_true
      else
        let ch = Cstruct.get_char data index in
        if ch = '\n' then
          handle_line () >>= fun continue ->
          if continue then consume data (index + 1) else Lwt.return_false
        else if Buffer.length pending >= max_line_bytes then
          send flow "Comando troppo lungo: sessione terminata." >|= fun () -> false
        else begin
          Buffer.add_char pending ch;
          consume data (index + 1)
        end
    in
    let rec read_loop () =
      Flow.read flow >>= function
      | Error _ | Ok `Eof -> Lwt.return_unit
      | Ok (`Data data) ->
          consume data 0 >>= fun continue ->
          if continue then read_loop () else Lwt.return_unit
    in
    Lwt.finalize
      (fun () ->
        Lwt.catch
          (fun () ->
            send flow ("Benvenuto!\n" ^ Engine.describe session) >>= read_loop)
          (function
            | Lwt.Canceled -> Lwt.fail Lwt.Canceled
            | _ -> Lwt.return_unit))
      (fun () ->
        Lwt.catch (fun () -> Flow.close flow) (fun _ -> Lwt.return_unit))
end

open Lwt.Infix

module Main
    (Stack : Mirage_stack.V4V6)
    (Kv : Mirage_kv.RO)
    (Time : Mirage_time.S) = struct
  let block_size = 512
  let max_size = 16 * 1024 * 1024
  let timeout_ns = 2_000_000_000L

  let error code message =
    let packet = Cstruct.create (5 + String.length message) in
    Cstruct.BE.set_uint16 packet 0 5;
    Cstruct.BE.set_uint16 packet 2 code;
    Cstruct.blit_from_string message 0 packet 4 (String.length message);
    Cstruct.set_uint8 packet (Cstruct.length packet - 1) 0;
    packet

  let data contents block =
    let offset = (block - 1) * block_size in
    let length = min block_size (String.length contents - offset) in
    let packet = Cstruct.create (4 + length) in
    Cstruct.BE.set_uint16 packet 0 3;
    Cstruct.BE.set_uint16 packet 2 block;
    Cstruct.blit_from_string contents offset packet 4 length;
    packet, length < block_size

  let parse_rrq packet =
    let length = Cstruct.length packet in
    let rec find_zero i =
      if i >= length then None
      else if Cstruct.get_uint8 packet i = 0 then Some i
      else find_zero (i + 1)
    in
    match find_zero 2 with
    | None -> Error "Malformed RRQ"
    | Some name_end when name_end = 2 -> Error "Empty filename"
    | Some name_end ->
        match find_zero (name_end + 1) with
        | None -> Error "Malformed mode"
        | Some mode_end when mode_end <> length - 1 ->
            Error "TFTP options are not supported"
        | Some mode_end ->
            let name = Cstruct.to_string (Cstruct.sub packet 2 (name_end - 2)) in
            let mode = Cstruct.to_string
                (Cstruct.sub packet (name_end + 1) (mode_end - name_end - 1)) in
            if String.lowercase_ascii mode <> "octet" then
              Error "Only octet mode is supported"
            else Ok name

  type transfer = {
    port : int;
    peer : Ipaddr.t;
    peer_port : int;
    changed : unit Lwt_condition.t;
    mutable block : int;
    mutable acknowledged : bool;
    mutable stopped : bool;
    mutable task : unit Lwt.t option;
  }

  let start stack kv =
    let udp = Stack.udp stack in
    let transfers : (int, transfer) Hashtbl.t = Hashtbl.create 32 in
    let next_port = ref 20000 in
    let send port destination destination_port packet =
      Lwt.catch
        (fun () ->
          Stack.UDP.write ~src_port:port ~dst:destination
            ~dst_port:destination_port udp packet
          >|= function Ok () -> true | Error _ -> false)
        (function Lwt.Canceled -> Lwt.fail Lwt.Canceled | _ -> Lwt.return_false)
    in
    let send_error port destination destination_port code message =
      send port destination destination_port (error code message) >|= fun _ -> ()
    in
    let allocate () =
      let rec search remaining =
        if remaining = 0 then None
        else begin
          let port = !next_port in
          next_port := if port = 29999 then 20000 else port + 1;
          if Hashtbl.mem transfers port then search (remaining - 1)
          else Some port
        end
      in
      search 10000
    in
    let release transfer =
      transfer.stopped <- true;
      Stack.UDP.unlisten udp ~port:transfer.port;
      Hashtbl.remove transfers transfer.port;
      Lwt.return_unit
    in
    let run transfer contents =
      let rec blocks block =
        if transfer.stopped then Lwt.return_unit
        else begin
          transfer.block <- block;
          transfer.acknowledged <- false;
          let packet, final_block = data contents block in
          let rec attempts retransmissions =
            if transfer.stopped then Lwt.return_false
            else if transfer.acknowledged then Lwt.return_true
            else
              send transfer.port transfer.peer transfer.peer_port packet >>= fun sent ->
              if not sent then Lwt.return_false
              else if transfer.stopped then Lwt.return_false
              else if transfer.acknowledged then Lwt.return_true
              else
                Lwt.pick [
                  (Lwt_condition.wait transfer.changed >|= fun () -> `Changed);
                  (Time.sleep_ns timeout_ns >|= fun () -> `Timeout)
                ] >>= function
                | `Changed ->
                    Lwt.return (transfer.acknowledged && not transfer.stopped)
                | `Timeout ->
                    if transfer.stopped then Lwt.return_false
                    else if transfer.acknowledged then Lwt.return_true
                    else if retransmissions = 5 then Lwt.return_false
                    else attempts (retransmissions + 1)
          in
          attempts 0 >>= fun acknowledged ->
          if acknowledged && not final_block then blocks (block + 1)
          else Lwt.return_unit
        end
      in
      Lwt.finalize (fun () -> blocks 1) (fun () -> release transfer)
    in
    let begin_transfer peer peer_port contents =
      match allocate () with
      | None -> send_error 69 peer peer_port 0 "No transfer ports available"
      | Some port ->
          let transfer = {
            port; peer; peer_port; changed = Lwt_condition.create ();
            block = 1; acknowledged = false; stopped = false; task = None;
          } in
          Hashtbl.add transfers port transfer;
          let receive ~src ~dst:_ ~src_port packet =
            if not (Ipaddr.compare src transfer.peer = 0)
               || src_port <> transfer.peer_port then
              send_error port src src_port 5 "Unknown transfer ID"
            else if transfer.stopped then Lwt.return_unit
            else if Cstruct.length packet < 2 then Lwt.return_unit
            else
              match Cstruct.BE.get_uint16 packet 0 with
              | 4 when Cstruct.length packet = 4 ->
                  let block = Cstruct.BE.get_uint16 packet 2 in
                  if block = transfer.block && not transfer.acknowledged then begin
                    transfer.acknowledged <- true;
                    Lwt_condition.broadcast transfer.changed ()
                  end;
                  (* All other ACKs, including the previous block, are ignored. *)
                  Lwt.return_unit
              | 5 ->
                  transfer.stopped <- true;
                  Lwt_condition.broadcast transfer.changed ();
                  Lwt.return_unit
              | _ -> Lwt.return_unit
          in
          Lwt.catch
            (fun () ->
              Stack.UDP.listen udp ~port receive;
              let task =
                Lwt.catch
                  (fun () -> run transfer contents)
                  (function
                    | Lwt.Canceled -> Lwt.return_unit
                    | _ -> release transfer)
              in
              transfer.task <- Some task;
              Lwt.async (fun () -> task);
              Lwt.return_unit)
            (fun _ ->
              release transfer >>= fun () ->
              send_error 69 peer peer_port 0 "Cannot start transfer")
    in
    let receive_request ~src ~dst:_ ~src_port packet =
      if Cstruct.length packet < 2 then
        send_error 69 src src_port 4 "Malformed request"
      else match Cstruct.BE.get_uint16 packet 0 with
      | 2 -> send_error 69 src src_port 4 "WRQ is not supported"
      | 1 ->
          begin match parse_rrq packet with
          | Error message -> send_error 69 src src_port 4 message
          | Ok filename ->
              Lwt.catch
                (fun () ->
                  Kv.get kv (Mirage_kv.Key.v filename) >>= function
                  | Error (`Not_found _) ->
                      send_error 69 src src_port 1 "File not found"
                  | Error _ -> send_error 69 src src_port 0 "Storage error"
                  | Ok contents when String.length contents >= max_size ->
                      send_error 69 src src_port 0 "File too large"
                  | Ok contents -> begin_transfer src src_port contents)
                (function
                  | Lwt.Canceled -> Lwt.fail Lwt.Canceled
                  | _ -> send_error 69 src src_port 0 "Storage error")
          end
      | 5 -> Lwt.return_unit
      | _ -> send_error 69 src src_port 4 "Expected RRQ"
    in
    Stack.UDP.listen udp ~port:69 receive_request;
    let forever, _ = Lwt.wait () in
    Lwt.finalize
      (fun () -> forever)
      (fun () ->
        Stack.UDP.unlisten udp ~port:69;
        let active = Hashtbl.fold (fun _ transfer acc -> transfer :: acc)
            transfers [] in
        List.iter (fun transfer ->
          match transfer.task with
          | Some task -> Lwt.cancel task
          | None -> ()) active;
        Lwt_list.iter_s release active)
end

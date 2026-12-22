open Lwt.Infix

module Main
    (Stack : Mirage_stack.V4V6)
    (Kv : Mirage_kv.RO)
    (Time : Mirage_time.S) = struct
  let first_port = 20000
  let port_count = 10000
  let block_size = 512
  let maximum_size = 16 * 1024 * 1024
  let timeout_ns = 2_000_000_000L
  let maximum_retries = 5

  type request = Read of string | Reject of int * string

  let error_packet code message =
    let packet = Cstruct.create (5 + String.length message) in
    Cstruct.BE.set_uint16 packet 0 5;
    Cstruct.BE.set_uint16 packet 2 code;
    Cstruct.blit_from_string message 0 packet 4 (String.length message);
    Cstruct.set_uint8 packet (Cstruct.length packet - 1) 0;
    packet

  let data_packet contents block =
    let offset = (block - 1) * block_size in
    let length = min block_size (String.length contents - offset) in
    let packet = Cstruct.create (4 + length) in
    Cstruct.BE.set_uint16 packet 0 3;
    Cstruct.BE.set_uint16 packet 2 block;
    Cstruct.blit_from_string contents offset packet 4 length;
    packet, length < block_size

  let parse_request packet =
    let malformed = Reject (4, "Malformed request") in
    if Cstruct.length packet < 2 then malformed
    else
      match Cstruct.BE.get_uint16 packet 0 with
      | 2 -> Reject (4, "Write requests are unsupported")
      | 1 ->
          let text = Cstruct.to_string (Cstruct.shift packet 2) in
          begin match String.index_opt text '\000' with
          | None -> malformed
          | Some filename_end ->
              begin match String.index_from_opt text (filename_end + 1) '\000' with
              | None -> malformed
              | Some mode_end ->
                  if filename_end = 0 || mode_end <> String.length text - 1 then
                    malformed
                  else
                    let filename = String.sub text 0 filename_end in
                    let mode =
                      String.sub text (filename_end + 1)
                        (mode_end - filename_end - 1)
                    in
                    if String.lowercase_ascii mode <> "octet" then
                      Reject (4, "Only octet mode is supported")
                    else Read filename
              end
          end
      | 3 | 4 | 5 -> Reject (5, "Unknown transfer ID")
      | _ -> Reject (4, "Illegal operation")

  let start stack kv =
    let udp = Stack.udp stack in
    let occupied = Array.make port_count false in
    let next_slot = ref 0 in
    let allocate () =
      let rec search count =
        if count = port_count then None
        else
          let slot = (!next_slot + count) mod port_count in
          if occupied.(slot) then search (count + 1)
          else begin
            occupied.(slot) <- true;
            next_slot := (slot + 1) mod port_count;
            Some (first_port + slot)
          end
      in
      search 0
    in
    let send ~port ~peer ~peer_port packet =
      Lwt.catch
        (fun () ->
          Stack.UDP.write udp ~src_port:port ~dst:peer ~dst_port:peer_port packet
          >|= function Ok () -> true | Error _ -> false)
        (fun _ -> Lwt.return_false)
    in
    let send_error ~port ~peer ~peer_port code message =
      send ~port ~peer ~peer_port (error_packet code message) >|= fun _ -> ()
    in
    let transfer ~port ~peer ~peer_port contents =
      let current_block = ref 1 in
      let waiting = ref None in
      let receive ~src ~dst:_ ~src_port packet =
        if not (Ipaddr.equal src peer) || src_port <> peer_port then
          send_error ~port ~peer:src ~peer_port:src_port 5 "Unknown transfer ID"
        else if Cstruct.length packet = 4
                && Cstruct.BE.get_uint16 packet 0 = 4 then begin
          let block = Cstruct.BE.get_uint16 packet 2 in
          if block = !current_block then begin
            match !waiting with
            | Some (promise, resolver) when Lwt.is_sleeping promise ->
                Lwt.wakeup_later resolver ()
            | _ -> ()
          end;
          (* ACKs for previous blocks, and unrelated ACKs, are ignored. *)
          Lwt.return_unit
        end else if Cstruct.length packet >= 4
                    && Cstruct.BE.get_uint16 packet 0 = 5 then begin
          (* A client ERROR aborts its transfer. *)
          begin match !waiting with
          | Some (promise, _) when Lwt.is_sleeping promise -> Lwt.cancel promise
          | _ -> ()
          end;
          Lwt.return_unit
        end else
          send_error ~port ~peer ~peer_port 4 "Expected an ACK"
      in
      let rec blocks block =
        current_block := block;
        let packet, final = data_packet contents block in
        let rec attempt retries =
          let ack, resolver = Lwt.task () in
          waiting := Some (ack, resolver);
          send ~port ~peer ~peer_port packet >>= fun sent ->
          if not sent then Lwt.return_unit
          else
            Lwt.pick [
              (ack >|= fun () -> `Ack);
              (Time.sleep_ns timeout_ns >|= fun () -> `Timeout);
            ] >>= function
            | `Ack ->
                waiting := None;
                if final then Lwt.return_unit else blocks (block + 1)
            | `Timeout ->
                waiting := None;
                if retries = maximum_retries then Lwt.return_unit
                else attempt (retries + 1)
        in
        attempt 0
      in
      Lwt.finalize
        (fun () ->
          Stack.UDP.listen udp ~port receive;
          Lwt.catch (fun () -> blocks 1) (fun _ -> Lwt.return_unit))
        (fun () ->
          waiting := None;
          Stack.UDP.unlisten udp ~port;
          occupied.(port - first_port) <- false;
          Lwt.return_unit)
    in
    let serve ~src ~dst:_ ~src_port packet =
      match parse_request packet with
      | Reject (code, message) ->
          send_error ~port:69 ~peer:src ~peer_port:src_port code message
      | Read filename ->
          (* Detach KV reads and transfers so the UDP callback returns promptly. *)
          Lwt.async (fun () ->
            Lwt.catch
              (fun () ->
                Kv.get kv (Mirage_kv.Key.v filename) >>= function
                | Error (`Not_found _) ->
                    send_error ~port:69 ~peer:src ~peer_port:src_port
                      1 "File not found"
                | Error _ ->
                    send_error ~port:69 ~peer:src ~peer_port:src_port
                      0 "Storage error"
                | Ok contents when String.length contents >= maximum_size ->
                    send_error ~port:69 ~peer:src ~peer_port:src_port
                      0 "File must be smaller than 16 MiB"
                | Ok contents ->
                    begin match allocate () with
                    | None ->
                        send_error ~port:69 ~peer:src ~peer_port:src_port
                          0 "No transfer ports available"
                    | Some port -> transfer ~port ~peer:src ~peer_port:src_port contents
                    end)
              (fun _ -> Lwt.return_unit));
          Lwt.return_unit
    in
    Stack.UDP.listen udp ~port:69 serve;
    Stack.listen stack
end

(* Mirage passes a runtime argument for the time device. This adapter keeps
   Main.start at the requested Stack.t -> Kv.t -> unit Lwt.t signature. *)
module Boot
    (Stack : Mirage_stack.V4V6)
    (Kv : Mirage_kv.RO)
    (Time : Mirage_time.S) = struct
  module Server = Main (Stack) (Kv) (Time)
  let start stack kv _time = Server.start stack kv
end

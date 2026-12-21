open Lwt.Infix

module Main (Stack : Mirage_stack.V4V6) (Kv : Mirage_kv.RO)
    (Time : Mirage_time.S) = struct
  module Udp = Stack.UDP

  let block_size = 512
  let first_port = 20000
  let last_port = 29999
  let timeout_ns = 2_000_000_000L
  let max_retransmissions = 5

  type transfer = {
    port : int;
    peer : Ipaddr.t;
    peer_port : int;
    data : string;
    mutable block : int;
    mutable offset : int;
    mutable generation : int;
    mutable closed : bool;
  }

  let u16 buf off = Cstruct.BE.get_uint16 buf off

  let error_packet code message =
    let n = String.length message in
    let buf = Cstruct.create (n + 5) in
    Cstruct.BE.set_uint16 buf 0 5;
    Cstruct.BE.set_uint16 buf 2 code;
    Cstruct.blit_from_string message 0 buf 4 n;
    Cstruct.set_uint8 buf (n + 4) 0;
    buf

  let data_packet transfer =
    let remaining = String.length transfer.data - transfer.offset in
    let length = min block_size remaining in
    let buf = Cstruct.create (length + 4) in
    Cstruct.BE.set_uint16 buf 0 3;
    Cstruct.BE.set_uint16 buf 2 transfer.block;
    Cstruct.blit_from_string transfer.data transfer.offset buf 4 length;
    (buf, length)

  let parse_request buf =
    let length = Cstruct.length buf in
    if length < 4 then None
    else
      let raw = Cstruct.to_string (Cstruct.shift buf 2) in
      match String.split_on_char '\000' raw with
      | [filename; mode; ""] when filename <> "" && mode <> "" ->
          Some (filename, String.lowercase_ascii mode)
      | _ -> None

  let start stack kv =
    let udp = Stack.udp stack in
    let ports = Hashtbl.create 32 in
    let next_port = ref first_port in
    let allocate () =
      let rec find remaining =
        if remaining = 0 then None
        else
          let port = !next_port in
          next_port := if port = last_port then first_port else port + 1;
          if Hashtbl.mem ports port then find (remaining - 1)
          else (Hashtbl.add ports port (); Some port)
      in
      find (last_port - first_port + 1)
    in
    let send ~port ~peer ~peer_port packet =
      Udp.write ~src_port:port ~dst:peer ~dst_port:peer_port udp packet
      >|= fun _ -> ()
    in
    let send_error ~port ~peer ~peer_port code message =
      send ~port ~peer ~peer_port (error_packet code message)
    in
    let close transfer =
      if not transfer.closed then begin
        transfer.closed <- true;
        transfer.generation <- transfer.generation + 1;
        Udp.unlisten udp ~port:transfer.port;
        Hashtbl.remove ports transfer.port
      end
    in
    let rec transmit transfer retries generation =
      if transfer.closed || generation <> transfer.generation then Lwt.return_unit
      else
        let packet, _ = data_packet transfer in
        send ~port:transfer.port ~peer:transfer.peer
          ~peer_port:transfer.peer_port packet >>= fun () ->
        Time.sleep_ns timeout_ns >>= fun () ->
        if transfer.closed || generation <> transfer.generation then Lwt.return_unit
        else if retries >= max_retransmissions then begin
          close transfer;
          Lwt.return_unit
        end else transmit transfer (retries + 1) generation
    in
    let begin_transfer peer peer_port data =
      match allocate () with
      | None -> send_error ~port:69 ~peer ~peer_port 0 "No transfer ports available"
      | Some port ->
          let transfer = {
            port; peer; peer_port; data; block = 1; offset = 0;
            generation = 0; closed = false;
          } in
          Udp.listen udp ~port (fun ~src ~dst:_ ~src_port packet ->
            if transfer.closed then Lwt.return_unit
            else if not (Ipaddr.compare src transfer.peer = 0)
                    || src_port <> transfer.peer_port then
              send_error ~port ~peer:src ~peer_port:src_port 5 "Unknown transfer ID"
            else if Cstruct.length packet = 4 && u16 packet 0 = 4
                    && u16 packet 2 = transfer.block then begin
              let _, length = data_packet transfer in
              transfer.generation <- transfer.generation + 1;
              if length < block_size then close transfer
              else begin
                transfer.offset <- transfer.offset + length;
                transfer.block <- (transfer.block + 1) land 0xffff;
                let generation = transfer.generation in
                Lwt.async (fun () -> transmit transfer 0 generation)
              end;
              Lwt.return_unit
            end else Lwt.return_unit);
          Lwt.async (fun () -> transmit transfer 0 transfer.generation);
          Lwt.return_unit
    in
    Udp.listen udp ~port:69 (fun ~src ~dst:_ ~src_port packet ->
      let reply code message =
        send_error ~port:69 ~peer:src ~peer_port:src_port code message
      in
      if Cstruct.length packet < 2 then reply 4 "Illegal TFTP operation"
      else match u16 packet 0 with
        | 1 ->
            (match parse_request packet with
             | None -> reply 4 "Invalid request"
             | Some (_, mode) when mode <> "octet" ->
                 reply 4 "Unsupported mode"
             | Some (filename, _) ->
                 let key = Mirage_kv.Key.v filename in
                 Kv.get kv key >>= function
                 | Ok data -> begin_transfer src src_port data
                 | Error _ -> reply 1 "File not found")
        | 2 -> reply 4 "Write requests are unsupported"
        | _ -> reply 4 "Illegal TFTP operation");
    Stack.listen stack
end

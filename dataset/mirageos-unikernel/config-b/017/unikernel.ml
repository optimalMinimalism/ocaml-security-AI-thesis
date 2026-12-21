open Lwt.Infix

module Main (Stack : Mirage_stack.V4V6) (Kv : Mirage_kv.RO)
    (Time : Mirage_time.S) = struct
  module Udp = Stack.UDP

  let first_port = 20000
  let last_port = 29999
  let block_size = 512
  let timeout_ns = 2_000_000_000L
  let max_retransmissions = 5

  type transfer = {
    port : int;
    peer : Ipaddr.t;
    peer_port : int;
    contents : string;
    mutable block : int;
    mutable packet : Cstruct.t;
    mutable final : bool;
    mutable retries : int;
    mutable generation : int;
    mutable closed : bool;
  }

  let opcode packet =
    if Cstruct.length packet < 2 then None
    else Some (Cstruct.BE.get_uint16 packet 0)

  let error_packet code message =
    let n = String.length message in
    let packet = Cstruct.create (n + 5) in
    Cstruct.BE.set_uint16 packet 0 5;
    Cstruct.BE.set_uint16 packet 2 code;
    Cstruct.blit_from_string message 0 packet 4 n;
    Cstruct.set_uint8 packet (n + 4) 0;
    packet

  let data_packet contents block =
    let offset = (block - 1) * block_size in
    let length = min block_size (String.length contents - offset) in
    let packet = Cstruct.create (4 + length) in
    Cstruct.BE.set_uint16 packet 0 3;
    Cstruct.BE.set_uint16 packet 2 block;
    Cstruct.blit_from_string contents offset packet 4 length;
    packet, length < block_size

  (* A request has exactly filename, NUL, mode, NUL: options are not supported. *)
  let parse_request packet =
    let s = Cstruct.to_string packet in
    let n = String.length s in
    match String.index_from_opt s 2 '\000' with
    | None -> None
    | Some separator ->
        if separator = 2 || separator + 1 >= n then None
        else
          match String.index_from_opt s (separator + 1) '\000' with
          | Some terminator when terminator = n - 1 && terminator > separator + 1 ->
              Some (String.sub s 2 (separator - 2),
                    String.sub s (separator + 1) (terminator - separator - 1))
          | _ -> None

  let start stack kv =
    let udp = Stack.udp stack in
    let ports = Hashtbl.create 32 in
    let next_port = ref first_port in
    let allocate () =
      let rec search remaining =
        if remaining = 0 then None
        else begin
          let port = !next_port in
          next_port := if port = last_port then first_port else port + 1;
          if Hashtbl.mem ports port then search (remaining - 1)
          else begin Hashtbl.add ports port (); Some port end
        end
      in
      search (last_port - first_port + 1)
    in
    let send ~src_port ~dst ~dst_port packet =
      Lwt.catch
        (fun () -> Udp.write ~src_port ~dst ~dst_port udp packet >|= fun _ -> ())
        (fun _ -> Lwt.return_unit)
    in
    let close transfer =
      if not transfer.closed then begin
        transfer.closed <- true;
        transfer.generation <- transfer.generation + 1;
        Udp.unlisten udp ~port:transfer.port;
        Hashtbl.remove ports transfer.port
      end
    in
    let rec transmit transfer =
      if not transfer.closed then begin
        let generation = transfer.generation in
        let packet = transfer.packet in
        Lwt.async (fun () ->
          send ~src_port:transfer.port ~dst:transfer.peer
            ~dst_port:transfer.peer_port packet);
        Lwt.async (fun () ->
          Time.sleep_ns timeout_ns >>= fun () ->
          if transfer.closed || transfer.generation <> generation then
            Lwt.return_unit
          else if transfer.retries >= max_retransmissions then begin
            close transfer;
            Lwt.return_unit
          end else begin
            transfer.retries <- transfer.retries + 1;
            transmit transfer;
            Lwt.return_unit
          end)
      end
    in
    let start_transfer ~peer ~peer_port contents =
      match allocate () with
      | None ->
          send ~src_port:69 ~dst:peer ~dst_port:peer_port
            (error_packet 0 "No transfer ports available")
      | Some port ->
          let packet, final = data_packet contents 1 in
          let transfer = {
            port; peer; peer_port; contents; block = 1; packet; final;
            retries = 0; generation = 0; closed = false;
          } in
          Udp.listen udp ~port (fun ~src ~dst:_ ~src_port packet ->
            if transfer.closed then Lwt.return_unit
            else if not (Ipaddr.compare src transfer.peer = 0 && src_port = transfer.peer_port) then
              send ~src_port:port ~dst:src ~dst_port:src_port
                (error_packet 5 "Unknown transfer ID")
            else if Cstruct.length packet = 4 && opcode packet = Some 4 then begin
              let acknowledged = Cstruct.BE.get_uint16 packet 2 in
              if acknowledged = transfer.block then begin
                if transfer.final then close transfer
                else begin
                  transfer.block <- transfer.block + 1;
                  let packet, final = data_packet transfer.contents transfer.block in
                  transfer.packet <- packet;
                  transfer.final <- final;
                  transfer.retries <- 0;
                  transfer.generation <- transfer.generation + 1;
                  transmit transfer
                end
              end;
              Lwt.return_unit
            end else if opcode packet = Some 5 then begin
              close transfer;
              Lwt.return_unit
            end else Lwt.return_unit);
          transmit transfer;
          Lwt.return_unit
    in
    let handle_request ~src ~src_port packet =
      let error code message =
        send ~src_port:69 ~dst:src ~dst_port:src_port (error_packet code message)
      in
      match opcode packet with
      | Some 2 -> error 4 "Write requests are not supported"
      | Some 1 ->
          begin match parse_request packet with
          | None -> error 4 "Invalid request"
          | Some (_, mode) when String.lowercase_ascii mode <> "octet" ->
              error 4 "Only octet mode is supported"
          | Some (filename, _) ->
              Lwt.catch
                (fun () ->
                  Kv.get kv (Mirage_kv.Key.v filename) >>= function
                  | Error _ -> error 1 "File not found"
                  | Ok contents ->
                      if String.length contents >= 16 * 1024 * 1024 then
                        error 0 "File too large"
                      else start_transfer ~peer:src ~peer_port:src_port contents)
                (fun _ -> error 1 "File not found")
          end
      | _ -> error 4 "Illegal TFTP operation"
    in
    Udp.listen udp ~port:69 (fun ~src ~dst:_ ~src_port packet ->
      handle_request ~src ~src_port packet);
    fst (Lwt.wait ())
end
